import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../api/offline_cache.dart';
import '../account/prefs_effects.dart';
import '../app_controller.dart';
import '../library/models.dart';
import '../library/quote_chips.dart';
import '../people/people_directory.dart';
import '../people/svg_raster.dart';

/// One picture of a person or a character, with the name it belongs to.
class ShareFace {
  const ShareFace(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// What the server holds that the picture of a quote can use, the way the web's share dialog gathers it:
/// the portraits of the people credited (first credited first), the pictures of the characters (for a film,
/// show or game), and the credited person's signature.
class SharePeople {
  const SharePeople({
    this.faces = const [],
    this.characterFaces = const [],
    this.signature,
  });

  static const none = SharePeople();

  final List<ShareFace> faces;
  final List<ShareFace> characterFaces;
  final ShareFace? signature;

  bool get isEmpty =>
      faces.isEmpty && characterFaces.isEmpty && signature == null;
}

/// Where the pictures of people come from. An interface so a test can stand in for the server.
abstract class SharePeopleSource {
  bool get available;

  /// What the server has for [quote] (from [work], or of no work). Never throws: a server that cannot be
  /// reached, or has nothing, gives [SharePeople.none].
  Future<SharePeople> forQuote(Quote quote, Work? work);
}

const _suffixes = {
  'jr',
  'jr.',
  'sr',
  'sr.',
  'inc',
  'inc.',
  'ltd',
  'ltd.',
  'llc',
  'llc.',
  'co',
  'co.',
};
final _numberSuffix = RegExp(r'^[0-9]+(st|nd|rd|th)?\.?$');
final _andInfix = RegExp(r'\s+and\s+', caseSensitive: false);
final _andLeading = RegExp(r'^and\s+', caseSensitive: false);

/// A credit split into the people it names, the way the server splits it (`metadata.SplitCredits`) and with the
/// separators the reader chose in Settings, which the server keeps (`creditSeparators`, ADR-0091). A single name passes
/// through whole; "and" splits only in a list ("Smith, Jones and Lee") or between two things of two words or more, so
/// "Daniels and Sons" stays one; Jr., Sr., Inc. and a bare number belong to the name before them; "et al" is dropped;
/// repeats are dropped whatever their case; and at most eight come back.
List<String> splitCredits(String credit) {
  final t = credit.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
  if (t.isEmpty) return const [];
  final seps = PrefsEffects.current.creditSeparators.toSet();
  if (seps.isEmpty) return [t];
  var list = false;
  var parts = [t];
  List<String> on(List<String> l, String sep) => [
    for (final p in l) ...p.split(sep),
  ];
  if (seps.contains('comma') && t.contains(',')) {
    list = true;
    parts = on(parts, ',');
  }
  if (seps.contains('semicolon') && t.contains(';')) {
    list = true;
    parts = on(parts, ';');
  }
  if (seps.contains('amp') && t.contains('&')) {
    list = true;
    parts = on(parts, '&');
  }
  if (seps.contains('and')) {
    parts = [for (final p in parts) ..._splitAnd(p, list)];
  }
  final merged = <String>[];
  for (final raw in parts) {
    final p = raw.trim();
    if (p.isEmpty) continue;
    final low = p.toLowerCase();
    if (low == 'et al' || low == 'et al.') continue;
    if ((_suffixes.contains(low) || _numberSuffix.hasMatch(low)) &&
        merged.isNotEmpty) {
      merged[merged.length - 1] += ', $p';
      continue;
    }
    merged.add(p);
  }
  final seen = <String>{};
  final out = <String>[];
  for (final p in merged) {
    if (!seen.add(p.toLowerCase())) continue;
    out.add(p);
    if (out.length == 8) break;
  }
  return out.isEmpty ? [t] : out;
}

List<String> _splitAnd(String p, bool list) {
  p = p.trim();
  if (p.isEmpty) return const [];
  if (list) {
    p = p.replaceFirst(_andLeading, '').trim();
    if (p.isEmpty) return const [];
  }
  final parts = p.split(_andInfix);
  if (parts.length < 2) return [p];
  if (!list) {
    for (final q in parts) {
      if (q.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length <
          2) {
        return [p];
      }
    }
  }
  return parts;
}

/// Gives the screens below it the [SharePeopleSource].
class PeopleScope extends InheritedWidget {
  const PeopleScope({super.key, required this.source, required super.child});

  final SharePeopleSource? source;

  static SharePeopleSource? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PeopleScope>()?.source;

  @override
  bool updateShouldNotify(PeopleScope old) => old.source != source;
}

/// Reads people's pictures from the paired server: `GET /people?kind=&name=` for a portrait and a signature,
/// `GET /dialogues?movie_id=` for the pictures of a film's characters, and `GET /covers/<file>` for the files.
class PairedSharePeople implements SharePeopleSource {
  PairedSharePeople(this._controller, [this._directory]);

  final AppController _controller;

  /// The phone's own copy of everyone's pictures; used first, so a picture can be made with no server in reach.
  final PeopleDirectory? _directory;

  @override
  bool get available => _controller.paired || _directory != null;

  static final _file = RegExp(r'^[A-Za-z0-9._-]+$');

  @override
  Future<SharePeople> forQuote(Quote quote, Work? work) async {
    if (!available) return SharePeople.none;
    try {
      await _directory?.ready();
      if (_controller.paired && !_offline) {
        try {
          final got = await _controller.withClient(
            (c) => _gather(c, quote, work),
          );
          if (got != null) return got;
        } on ApiException {
          // the server is out of reach: what the phone holds is still offered
        }
      }
      return await _gather(null, quote, work);
    } on Object {
      return SharePeople.none;
    }
  }

  /// Whether the server is out of reach: the last request did not get there, or a screen is drawing the kept copy.
  bool get _offline =>
      _controller.offline.link.value == ServerLink.unreachable ||
      _controller.offline.servedFrom.value != null;

  /// A picture the phone already holds (read from its own copy), or null. The person page keeps small copies, so one
  /// of those serves when the original is not on the phone and cannot be fetched.
  Future<Uint8List?> _held(String name) async {
    if (name.isEmpty) return null;
    try {
      final d = _directory;
      final f = _offline
          ? await d?.keptCopy(name) ?? await d?.file(name)
          : await d?.file(name) ?? await d?.keptCopy(name);
      if (f == null) return null;
      final b = await f.readAsBytes();
      if (b.isEmpty) return null;
      return looksLikeSvg(b) ? await svgToPng(b) : b;
    } on Object {
      return null;
    }
  }

  Future<SharePeople> _gather(ApiClient? c, Quote q, Work? w) async {
    final screen =
        w != null &&
        (w.kind == WorkKind.film ||
            w.kind == WorkKind.show ||
            w.kind == WorkKind.game);
    final String kind;
    final List<String> names;
    if (w == null) {
      kind = 'speaker';
      names = splitCredits(q.speaker);
    } else if (screen) {
      kind = 'actor';
      names = [
        for (final chip in chipsFor(q, w))
          if (chip.kind == ChipKind.character && chip.actor.isNotEmpty)
            ...splitCredits(chip.actor),
      ];
    } else {
      kind = 'author';
      names = splitCredits(w.creator);
    }

    final faces = <ShareFace>[];
    ShareFace? signature;
    for (final name in names) {
      // a person saved under another of their roles counts too
      final held =
          _directory?.person(kind, name) ?? _directory?.anyPerson(name);
      Uint8List? image, sig;
      if (held != null) {
        image = await _held(held.image);
        if (signature == null) sig = await _held(held.signature);
      }
      if (c != null &&
          !_offline &&
          (image == null || (signature == null && sig == null))) {
        final person = await _person(c, kind, name);
        if (person != null) {
          image ??= await _bytes(c, person['image_path']);
          if (signature == null) {
            sig ??= await _bytes(c, person['signature_path']);
          }
        }
      }
      if (image != null) faces.add(ShareFace(name, image));
      if (signature == null && sig != null) signature = ShareFace(name, sig);
    }

    final characters = <ShareFace>[];
    // the pictures of the characters named as speaking, from the phone's copy (a book has them too)
    for (final name in speakerNames(q.speaker)) {
      final bytes = await _held(_directory?.characterImage(name) ?? '');
      if (bytes != null) characters.add(ShareFace(name, bytes));
    }
    if (c != null &&
        !_offline &&
        characters.isEmpty &&
        screen &&
        q.serverId != null &&
        w.serverId != null) {
      final rows = await c.getJson('/dialogues?movie_id=${w.serverId}');
      final list = rows is Map ? rows['dialogues'] : null;
      if (list is List) {
        for (final r in list) {
          if (r is Map && r['id'] == q.serverId) {
            final imgs = r['character_images'];
            if (imgs is List) {
              for (final i in imgs) {
                if (i is! Map) continue;
                final bytes = await _bytes(c, i['path']);
                if (bytes != null) {
                  characters.add(ShareFace('${i['name'] ?? ''}', bytes));
                }
              }
            }
            break;
          }
        }
      }
    }
    return SharePeople(
      faces: faces,
      characterFaces: characters,
      signature: signature,
    );
  }

  Future<Map?> _person(ApiClient c, String kind, String name) async {
    final r = await c.getJson(
      '/people?kind=$kind&name=${Uri.encodeQueryComponent(name)}',
    );
    if (r is Map && r['exists'] == true && r['person'] is Map) {
      return r['person'] as Map;
    }
    return null;
  }

  Future<Uint8List?> _bytes(ApiClient c, Object? file) async {
    if (file is! String || !_file.hasMatch(file)) return null;
    try {
      final b = await c.getBytes('/covers/$file');
      if (b.isEmpty) return null;
      // a signature is often a vector picture; the share picture draws bitmaps, so draw it into one here
      return looksLikeSvg(b) ? await svgToPng(b) : b;
    } on Object {
      return null;
    }
  }
}
