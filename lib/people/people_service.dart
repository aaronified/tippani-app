import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../api/server_call.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import 'choices.dart';

/// One work a person is credited on (a book they wrote, a film they directed).
class PersonCredit {
  const PersonCredit({
    required this.kind,
    required this.workId,
    required this.title,
    this.role = '',
    this.cover = '',
    this.year = 0,
    this.mediaType = '',
  });

  /// 'book' or 'movie'.
  final String kind;
  final int workId;
  final String title;
  final String role;
  final String cover;
  final int year;
  final String mediaType;

  static PersonCredit? fromJson(Object? j) {
    if (j is! Map) return null;
    final title = '${j['title'] ?? ''}';
    if (title.isEmpty) return null;
    return PersonCredit(
      kind: '${j['kind'] ?? ''}',
      workId: _int(j['work_id']),
      title: title,
      role: '${j['role'] ?? ''}',
      cover: '${j['cover'] ?? ''}',
      year: _int(j['year']),
      mediaType: '${j['media_type'] ?? ''}',
    );
  }
}

/// One cast row: a character in a work and who played them.
class CastAppearance {
  const CastAppearance({
    this.castId = 0,
    required this.kind,
    required this.workId,
    required this.workTitle,
    this.character = '',
    this.actor = '',
    this.actorImage = '',
    this.characterImage = '',
  });

  /// The cast row's id on the server; what a character's picture is promoted from and what leaving the work names.
  final int castId;
  final String kind;
  final int workId;
  final String workTitle;
  final String character;
  final String actor;
  final String actorImage;
  final String characterImage;

  static CastAppearance? fromJson(Object? j) {
    if (j is! Map) return null;
    return CastAppearance(
      castId: _int(j['cast_id']),
      kind: '${j['kind'] ?? ''}',
      workId: _int(j['work_id']),
      workTitle: '${j['work_title'] ?? ''}',
      character: '${j['character'] ?? ''}',
      actor: '${j['actor'] ?? ''}',
      actorImage: '${j['actor_image'] ?? ''}',
      // The server's cast row names the character's picture `image`.
      characterImage:
          '${j['image'] ?? j['character_image'] ?? j['character_image_path'] ?? ''}',
    );
  }
}

/// One quote a person or character is linked to.
class LineOf {
  const LineOf({
    required this.id,
    required this.text,
    this.name = '',
    this.workId = 0,
    this.workTitle = '',
    this.favourite = false,
  });

  final int id;
  final String text;

  /// How the quote spells the person or character.
  final String name;
  final int workId;
  final String workTitle;
  final bool favourite;

  static LineOf? fromJson(Object? j) {
    if (j is! Map) return null;
    final text = '${j['text'] ?? ''}';
    if (text.isEmpty) return null;
    return LineOf(
      id: _int(j['id']),
      text: text,
      name: '${j['name'] ?? ''}',
      workId: _int(j['work_id']),
      workTitle: '${j['work_title'] ?? ''}',
      favourite: j['favorite'] == true,
    );
  }
}

/// A link on a person or character: its address and where it points (a provider's name, or the host).
class PageLink {
  const PageLink(this.url, this.label, [this.mark = '']);

  final String url;
  final String label;

  /// The slug of the bundled mark for the provider the address belongs to; '' for any other site.
  final String mark;
}

/// The providers a link is recognised by, in the order the web lists them: a name for the chip.
// a getter, so the words follow a change of language
List<(String, String, String)> get _providers => [
  (r'(^|\.)imdb\.com$', 'IMDb', 'imdb'),
  (r'(^|\.)themoviedb\.org$', 'TMDB', 'tmdb'),
  (r'(^|\.)thetvdb\.com$', 'TheTVDB', 'tvdb'),
  (
    r'(^|\.)letterboxd\.com$',
    tx('vocab.source.letterboxd.label'),
    'letterboxd',
  ),
  (r'(^|\.)igdb\.com$', 'IGDB', 'igdb'),
  (r'(^|\.)wikipedia\.org$', tx('vocab.source.wikipedia.label'), 'wikipedia'),
  (r'(^|\.)(fandom|wikia)\.com$', tx('vocab.source.fandom.label'), 'fandom'),
  (r'(^|\.)wikidata\.org$', tx('vocab.source.wikidata.label'), 'wikidata'),
  (r'(^|\.)wikimedia\.org$', tx('vocab.source.wikimedia.label'), 'wikimedia'),
  (
    r'(^|\.)openlibrary\.org$',
    tx('vocab.source.openlibrary.label'),
    'openlibrary',
  ),
  (r'^books\.google\.[a-z.]+$', tx('vocab.source.google.label'), 'google'),
  (r'(^|\.)amazon\.[a-z.]+$', tx('vocab.source.amazon.label'), 'amazon'),
];

String _markOf(String host) {
  for (final (re, _, slug) in _providers) {
    if (RegExp(re, caseSensitive: false).hasMatch(host)) return slug;
  }
  return '';
}

/// The stored links field (free text, an address per line, an optional ` | name` after it) as chips: a recognised
/// provider gets its name, anything else the host, a name the reader gave wins.
List<PageLink> parseLinks(String text) {
  final out = <PageLink>[];
  final seen = <String>{};
  for (final line in text.split('\n')) {
    final cut = line.indexOf('|');
    final head = cut < 0 ? line : line.substring(0, cut);
    final label = cut < 0 ? '' : line.substring(cut + 1).trim();
    final tokens = head
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    for (var i = 0; i < tokens.length; i++) {
      final tok = tokens[i];
      final uri = Uri.tryParse(tok);
      if (uri == null ||
          !(uri.scheme == 'http' || uri.scheme == 'https') ||
          uri.host.isEmpty ||
          !seen.add(tok)) {
        continue;
      }
      var name = '';
      if (i == tokens.length - 1) name = label;
      if (name.isEmpty) {
        for (final (re, n, _) in _providers) {
          if (RegExp(re, caseSensitive: false).hasMatch(uri.host)) {
            name = n;
            break;
          }
        }
      }
      out.add(
        PageLink(
          tok,
          name.isEmpty ? uri.host.replaceFirst(RegExp(r'^www\.'), '') : name,
          _markOf(uri.host),
        ),
      );
    }
  }
  return out;
}

/// Everything the server holds about one person.
class PersonDetail {
  const PersonDetail({
    required this.id,
    required this.name,
    this.kinds = const [],
    this.sortName = '',
    this.bio = '',
    this.born = '',
    this.died = '',
    this.links = '',
    this.note = '',
    this.image = '',
    this.imageSource = '',
    this.signature = '',
    this.signatureSource = '',
    this.aliases = const [],
    this.credits = const [],
    this.roles = const [],
    this.lines = const [],
    this.sharedLines = 0,
    this.quotes = 0,
    this.favourites = 0,
    this.source = '',
    this.sourceId = '',
    this.choice,
    this.linkSources = const {},
  });

  final int id;
  final String name;
  final List<String> kinds;
  final String sortName, bio, born, died, links, note;
  final String image, imageSource, signature, signatureSource;
  final List<String> aliases;
  final List<PersonCredit> credits;
  final List<CastAppearance> roles;
  final List<LineOf> lines;
  final int sharedLines, quotes, favourites;

  static PersonDetail? fromJson(Object? j) {
    if (j is! Map) return null;
    return PersonDetail(
      id: _int(j['id']),
      name: '${j['name'] ?? ''}',
      kinds: _strings(j['kinds']),
      sortName: '${j['sort_name'] ?? ''}',
      bio: '${j['bio'] ?? ''}',
      born: '${j['born'] ?? ''}',
      died: '${j['died'] ?? ''}',
      links: '${j['links'] ?? ''}',
      note: '${j['note'] ?? ''}',
      image: '${j['image_path'] ?? ''}',
      imageSource: '${j['image_source'] ?? ''}',
      signature: '${j['signature_path'] ?? ''}',
      signatureSource: '${j['signature_source'] ?? ''}',
      aliases: _strings(j['aliases']),
      credits: _list(j['credits'], PersonCredit.fromJson),
      roles: _list(j['roles'], CastAppearance.fromJson),
      lines: _list(j['lines'], LineOf.fromJson),
      sharedLines: _int(j['shared_lines']),
      quotes: _int(j['quotes']),
      favourites: _int(j['favourites']),
      source: '${j['source'] ?? ''}',
      sourceId: '${j['source_id'] ?? ''}',
      choice: ChoiceRef.fromJson(j['choice']),
      linkSources: {
        if (j['link_sources'] case final Map<Object?, Object?> m)
          for (final e in m.entries) '${e.key}': '${e.value}',
      },
    );
  }

  /// Which source's record this is, and its id there; '' where nobody has said.
  final String source, sourceId;

  /// The question of who this name means, where one stands.
  final ChoiceRef? choice;

  /// Who gave each of [links], by address; 'manual', or none recorded, is the reader's own.
  final Map<String, String> linkSources;
}

/// Everything the server holds about one character.
class CharacterDetail {
  const CharacterDetail({
    required this.id,
    required this.name,
    this.description = '',
    this.sortName = '',
    this.born = '',
    this.links = '',
    this.note = '',
    this.image = '',
    this.aliases = const [],
    this.appearances = const [],
    this.lines = const [],
    this.sharedLines = 0,
    this.quotes = 0,
    this.favourites = 0,
  });

  final int id;
  final String name;
  final String description, sortName, born, links, note, image;
  final List<String> aliases;
  final List<CastAppearance> appearances;
  final List<LineOf> lines;
  final int sharedLines, quotes, favourites;

  static CharacterDetail? fromJson(Object? j) {
    if (j is! Map) return null;
    return CharacterDetail(
      id: _int(j['id']),
      name: '${j['name'] ?? ''}',
      description: '${j['description'] ?? ''}',
      sortName: '${j['sort_name'] ?? ''}',
      born: '${j['born'] ?? ''}',
      links: '${j['links'] ?? ''}',
      note: '${j['note'] ?? ''}',
      image: '${j['image_path'] ?? ''}',
      aliases: _strings(j['aliases']),
      appearances: _list(j['appearances'], CastAppearance.fromJson),
      lines: _list(j['lines'], LineOf.fromJson),
      sharedLines: _int(j['shared_lines']),
      quotes: _int(j['quotes']),
      favourites: _int(j['favourites']),
    );
  }
}

int _int(Object? v) => v is int ? v : (v is num ? v.toInt() : 0);

List<String> _strings(Object? v) => v is List
    ? [
        for (final x in v)
          if ('$x'.isNotEmpty) '$x',
      ]
    : const [];

List<T> _list<T>(Object? v, T? Function(Object?) from) => v is List
    ? [
        for (final x in v)
          if (from(x) != null) from(x) as T,
      ]
    : const [];

/// The fields of a person that can be changed from the phone; a null one is left as it is.
class PersonEdit {
  const PersonEdit({
    this.name,
    this.sortName,
    this.bio,
    this.born,
    this.died,
    this.links,
    this.note,
  });

  final String? name, sortName, bio, born, died, links, note;

  Map<String, Object?> toJson() => {
    'name': ?name,
    'sort_name': ?sortName,
    'bio': ?bio,
    'born': ?born,
    'died': ?died,
    'links': ?links,
    'note': ?note,
  };
}

/// Where the pages of people and characters come from, and where edits to a person go. An interface so a test can
/// stand in for the server. Every call throws a [ServerException] (with words for the reader) when it cannot be done.
abstract class PeopleService {
  /// Whether the server can be asked right now.
  bool get available;

  Future<PersonDetail?> person(int id);
  Future<CharacterDetail?> character(int id);

  /// Changes some fields of a person and returns the person as the server now has them.
  Future<PersonDetail?> save(int id, PersonEdit edit);

  /// Sets the portrait from a picture the reader chose.
  Future<void> uploadPortrait(int id, Uint8List bytes, String fileName);

  /// Sets the portrait from a picture at an address: the server fetches it and keeps its own copy. Throws with the
  /// server's words when the address cannot be fetched.
  Future<void> setPortraitFromLink(int id, String url);

  /// Takes the portrait away.
  Future<void> clearPortrait(int id);

  /// Asks the server's sources for a portrait, bio and dates; returns the sentence for the reader saying what was
  /// filled.
  Future<String> fetch(int id);

  /// Sets the signature from a picture the reader chose. [source] credits where it came from ('wikidata' for one
  /// the server looked up; empty for the reader's own).
  Future<void> uploadSignature(
    int id,
    Uint8List bytes,
    String fileName, {
    String source = '',
  });

  /// Asks the server to look for the person's signature. Null when it found none; otherwise the picture, which is
  /// not stored until the reader accepts it (then it goes through [uploadSignature]).
  Future<Uint8List?> lookUpSignature(int id);

  /// Takes the signature away.
  Future<void> clearSignature(int id);

  /// Finds or makes the record for [name] under [kind] (author, speaker ...) and returns its id.
  Future<int> ensure(String kind, String name);
}

/// The paired server's people.
class PairedPeopleService implements PeopleService {
  PairedPeopleService(this._controller);

  final AppController _controller;

  @override
  bool get available => _controller.paired;

  @override
  Future<PersonDetail?> person(int id) => serverCall<PersonDetail?>(
    _controller,
    (c) async => PersonDetail.fromJson(await c.getJson('/people/id/$id')),
  );

  @override
  Future<CharacterDetail?> character(int id) => serverCall<CharacterDetail?>(
    _controller,
    (c) async => CharacterDetail.fromJson(await c.getJson('/characters/$id')),
  );

  @override
  Future<PersonDetail?> save(int id, PersonEdit edit) =>
      serverCall<PersonDetail?>(_controller, (c) async {
        await c.putJson('/people/id/$id', edit.toJson());
        return PersonDetail.fromJson(await c.getJson('/people/id/$id'));
      });

  @override
  Future<void> uploadPortrait(int id, Uint8List bytes, String fileName) =>
      serverCall<void>(_controller, (c) async {
        await c.postFile('/people/id/$id/portrait', 'file', bytes, fileName);
      });

  @override
  Future<void> setPortraitFromLink(int id, String url) =>
      serverCall<void>(_controller, (c) async {
        await c.putJson('/people/id/$id', {'image_url': url});
      });

  @override
  Future<void> clearPortrait(int id) =>
      serverCall<void>(_controller, (c) async {
        await c.putJson('/people/id/$id', {'clear_image': true});
      });

  @override
  Future<String> fetch(int id) => serverCall<String>(_controller, (c) async {
    Future<PersonDetail?> read() async =>
        PersonDetail.fromJson(await c.getJsonLive('/people/id/$id'));
    // what the server holds now, not a copy the phone kept: the answer is said by what it adds to this
    final before = await read();
    final r = await c.postJson('/people/id/$id/fetch', const {});
    // several people share the name and the server is asking which: nothing was filled
    final asked = ChoiceRef.fromJson(r is Map ? r['choice'] : null);
    if (asked != null) throw ChoiceAsked(asked, name: before?.name ?? '');
    final after =
        PersonDetail.fromJson(r is Map ? r['person'] : null) ?? await read();
    if (after == null) {
      throw ServerException(tx('app.server_call.unexpected'));
    }
    return fetchedWords(filledOnPerson(before, after));
  });

  @override
  Future<void> uploadSignature(
    int id,
    Uint8List bytes,
    String fileName, {
    String source = '',
  }) => serverCall<void>(_controller, (c) async {
    await c.postFile(
      '/people/id/$id/signature',
      'file',
      bytes,
      fileName,
      fields: {if (source.isNotEmpty) 'source': source},
    );
  });

  @override
  Future<Uint8List?> lookUpSignature(int id) =>
      serverCall<Uint8List?>(_controller, (c) async {
        final r = await c.postJson('/people/id/$id/signature/fetch', const {});
        final asked = ChoiceRef.fromJson(r is Map ? r['choice'] : null);
        if (asked != null) throw ChoiceAsked(asked, name: '');
        if (r is! Map || r['found'] != true) return null;
        final image = '${r['image'] ?? ''}';
        final at = image.indexOf(',');
        if (at < 0) return null;
        try {
          return base64Decode(image.substring(at + 1));
        } on FormatException {
          return null;
        }
      });

  @override
  Future<void> clearSignature(int id) =>
      serverCall<void>(_controller, (c) async {
        await c.putJson('/people/id/$id', {'clear_signature': true});
      });

  @override
  Future<int> ensure(String kind, String name) => serverCall<int>(_controller, (
    c,
  ) async {
    final r = await c.postJson('/people/ensure', {'kind': kind, 'name': name});
    return r is Map ? _int(r['id']) : 0;
  });
}

/// Gives the screens below it the [PeopleService].
class PeopleServiceScope extends InheritedWidget {
  const PeopleServiceScope({
    super.key,
    required this.service,
    required super.child,
  });

  final PeopleService? service;

  static PeopleService? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PeopleServiceScope>()?.service;

  @override
  bool updateShouldNotify(PeopleServiceScope old) => old.service != service;
}
