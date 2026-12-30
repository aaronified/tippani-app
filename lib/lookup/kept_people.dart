/// What this phone looked up about people, kept on it until the server has it (ADR-0157).
///
/// A person's record is the server's; the phone holds no copy of it. This is what a lookup of the phone's own found,
/// by name, so a phone with no server, or one that cannot reach it, still shows it, and so it is not lost: at a sync
/// it is filed on the server's record, filling only what that record has nothing in.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/offline_writes.dart';
import '../api/server_call.dart';
import '../people/people_directory.dart' show foldName;
import '../people/people_service.dart';
import 'lookups.dart' show phoneShouldTry;

/// [p]'s links without what a supplier gave it, as the server drops them when somebody else is chosen: an address
/// recorded as a supplier's, and the old identity's own page. One the reader typed, or whose source was never
/// recorded, stays.
String _readersLinks(PersonDetail p) => [
  for (final line in p.links.split('\n'))
    if (line.trim().isNotEmpty &&
        !line.split('|').first.split(RegExp(r'\s+')).any((address) {
          final from = p.linkSources[address] ?? '';
          return (from.isNotEmpty && from != 'manual') ||
              (p.sourceId.isNotEmpty &&
                  address.split('/').contains(p.sourceId));
        }))
      line,
].join('\n');

/// [held], a record's links field, with the addresses in [found] (by provider) that it has none of.
String addLinks(String held, Map<String, String> found) {
  final have = parseLinks(held);
  final urls = {for (final l in have) l.url};
  final marks = {
    for (final l in have)
      if (l.mark.isNotEmpty) l.mark,
  };
  final add = [
    for (final e in found.entries)
      if (e.value.isNotEmpty &&
          !urls.contains(e.value) &&
          !marks.contains(e.key))
        e.value,
  ];
  if (add.isEmpty) return held;
  return [if (held.trim().isNotEmpty) held.trimRight(), ...add].join('\n');
}

class KeptPerson {
  const KeptPerson({
    required this.name,
    required this.kind,
    this.serverId = 0,
    this.bio = '',
    this.born = '',
    this.died = '',
    this.links = const {},
    this.portrait = '',
    this.signature = '',
    this.unsent = true,
    this.chosen = false,
    this.first = false,
    this.decided = const {},
  });

  /// The name looked up and the role it was looked up as ('author', 'actor', 'studio' ...).
  final String name, kind;

  /// The server's record, where the lookup was for one; 0 where only the name is known.
  final int serverId;
  final String bio, born, died;

  /// Provider to address.
  final Map<String, String> links;

  /// Files in the phone's cover folder.
  final String portrait, signature;

  /// The server has not been given this yet.
  final bool unsent;

  /// The reader picked this person among several of the name (ADR-0164), so it takes the place of what a record held
  /// from somebody else.
  final bool chosen;

  /// Nothing had been looked up about the name on this phone when they were picked, so a record that also names no
  /// identity holds nothing fetched: its facts are the reader's own, and only its gaps are filled.
  final bool first;

  /// What the reader has set on the record themselves since picking ('bio', 'born', 'died', 'links', 'portrait',
  /// 'signature'), which stays as they left it.
  final Set<String> decided;

  bool get isEmpty =>
      bio.isEmpty &&
      born.isEmpty &&
      died.isEmpty &&
      links.isEmpty &&
      portrait.isEmpty &&
      signature.isEmpty;

  KeptPerson copyWith({
    int? serverId,
    String? bio,
    String? born,
    String? died,
    Map<String, String>? links,
    String? portrait,
    String? signature,
    bool? unsent,
    bool? chosen,
    Set<String>? decided,
  }) => KeptPerson(
    name: name,
    kind: kind,
    serverId: serverId ?? this.serverId,
    bio: bio ?? this.bio,
    born: born ?? this.born,
    died: died ?? this.died,
    links: links ?? this.links,
    portrait: portrait ?? this.portrait,
    signature: signature ?? this.signature,
    unsent: unsent ?? this.unsent,
    chosen: chosen ?? this.chosen,
    first: first,
    decided: decided ?? this.decided,
  );

  /// The page of a name the server holds no record of, or cannot be asked about.
  PersonDetail asDetail() => PersonDetail(
    id: 0,
    name: name,
    kinds: [kind],
    bio: bio,
    born: born,
    died: died,
    links: addLinks('', links),
    image: portrait,
    signature: signature,
  );

  /// [p] with what it has nothing in taken from here, while the server has not been given it. Once it has, the
  /// record is the server's and an emptied field stays empty. Where the reader [chosen] this person, everything
  /// fetched about whoever was there gives way to them, down to what they have nothing of, so one page never mixes
  /// two people; what the reader typed or uploaded stays, as far as the record tells it apart.
  PersonDetail over(PersonDetail p) {
    if (!unsent) return p;
    final whole = chosen && !(first && p.sourceId.isEmpty);
    String fill(String held, String found) => held.isEmpty ? found : held;
    String fact(String field, String held, String found) =>
        decided.contains(field)
        ? held
        : whole
        ? found
        : fill(held, found);
    // a picture with no source on record is taken for the reader's own, as the server takes it
    String picture(String field, String held, String source, String found) =>
        decided.contains(field) ||
            (held.isNotEmpty && (source.isEmpty || source == 'manual'))
        ? held
        : whole || (chosen && found.isNotEmpty)
        ? found
        : fill(held, found);
    return PersonDetail(
      id: p.id,
      name: p.name,
      kinds: p.kinds,
      sortName: p.sortName,
      bio: fact('bio', p.bio, bio),
      born: fact('born', p.born, born),
      died: fact('died', p.died, died),
      links: decided.contains('links')
          ? p.links
          : addLinks(whole ? _readersLinks(p) : p.links, links),
      note: p.note,
      image: picture('portrait', p.image, p.imageSource, portrait),
      imageSource: p.imageSource,
      signature: picture(
        'signature',
        p.signature,
        p.signatureSource,
        signature,
      ),
      signatureSource: p.signatureSource,
      aliases: p.aliases,
      credits: p.credits,
      roles: p.roles,
      lines: p.lines,
      sharedLines: p.sharedLines,
      quotes: p.quotes,
      favourites: p.favourites,
      source: p.source,
      sourceId: p.sourceId,
      choice: p.choice,
      linkSources: p.linkSources,
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'kind': kind,
    'server_id': serverId,
    'bio': bio,
    'born': born,
    'died': died,
    'links': links,
    'portrait': portrait,
    'signature': signature,
    'unsent': unsent,
    if (chosen) 'chosen': true,
    if (first) 'first': true,
    if (decided.isNotEmpty) 'decided': [...decided],
  };

  static KeptPerson? fromJson(Object? j) {
    if (j is! Map) return null;
    final name = '${j['name'] ?? ''}';
    if (name.isEmpty) return null;
    final links = j['links'];
    return KeptPerson(
      name: name,
      kind: '${j['kind'] ?? 'author'}',
      serverId: j['server_id'] is int ? j['server_id'] as int : 0,
      bio: '${j['bio'] ?? ''}',
      born: '${j['born'] ?? ''}',
      died: '${j['died'] ?? ''}',
      links: {
        if (links is Map)
          for (final e in links.entries) '${e.key}': '${e.value}',
      },
      portrait: '${j['portrait'] ?? ''}',
      signature: '${j['signature'] ?? ''}',
      unsent: j['unsent'] != false,
      chosen: j['chosen'] == true,
      first: j['first'] == true,
      decided: {
        if (j['decided'] case final List<Object?> d)
          for (final x in d) '$x',
      },
    );
  }
}

/// The kept records, one a name, in one file.
class KeptPeople extends ChangeNotifier {
  /// [file] is where they are written; with none they last as long as this object.
  KeptPeople({this.file, this.read}) {
    ready = _read();
  }

  final Future<File> Function()? file;

  /// The bytes of a picture kept on the phone, for sending; null when it is gone.
  final Future<Uint8List?> Function(String name)? read;

  late final Future<void> ready;
  final _rows = <String, KeptPerson>{};

  /// How many records the server has not been given.
  int get unsent => _rows.values.where((r) => r.unsent).length;

  KeptPerson? find(String name) => _rows[foldName(name)];

  Future<void> _read() async {
    final at = file;
    if (at == null) return;
    try {
      final f = await at();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is! List) return;
      for (final x in j) {
        final r = KeptPerson.fromJson(x);
        if (r != null) _rows.putIfAbsent(foldName(r.name), () => r);
      }
      notifyListeners();
    } on Object {
      // a damaged file: the lookups can be made again
    }
  }

  Future<void> _write() async {
    final at = file;
    notifyListeners();
    if (at == null) return;
    try {
      final f = await at();
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.part');
      await tmp.writeAsString(
        jsonEncode([for (final r in _rows.values) r.toJson()]),
        flush: true,
      );
      await tmp.rename(f.path);
    } on FileSystemException {
      // kept in memory for this run
    }
  }

  Future<void> put(KeptPerson r) async {
    await ready;
    if (r.isEmpty) return remove(r.name);
    _rows[foldName(r.name)] = r;
    await _write();
  }

  Future<void> remove(String name) async {
    await ready;
    if (_rows.remove(foldName(name)) != null) await _write();
  }

  /// The pairing ended: what was looked up for that account goes with it.
  Future<void> clear() async {
    await ready;
    _rows.clear();
    await _write();
  }

  Future<void>? _sending;

  /// Files what the server has not been given, filling only what its records have nothing in. Stops at the first
  /// one it cannot be asked about; one it refuses is dropped from the queue and told to [dropped].
  Future<void> send(
    PeopleService server, {
    Future<void> Function(List<RefusedWrite>)? dropped,
  }) => _sending ??= _send(server, dropped).whenComplete(() => _sending = null);

  Future<void> _send(
    PeopleService server,
    Future<void> Function(List<RefusedWrite>)? dropped,
  ) async {
    await ready;
    if (!server.available) return;
    for (final r in [..._rows.values]) {
      if (!r.unsent) continue;
      try {
        // finds the record of this name or makes it: sending twice makes no second one
        final id = r.serverId > 0
            ? r.serverId
            : await server.ensure(r.kind, r.name);
        if (id <= 0) continue;
        // never the phone's kept copy: what is empty now is what may be filled
        final p = await readLive(() => server.person(id));
        if (p == null) continue;
        // the server is asking who this name means, or was told it is nobody it could offer: what this phone found by
        // the name alone is not filed over that (ADR-0164)
        if (p.choice != null && !r.chosen) {
          await remove(r.name);
          continue;
        }
        String? fill(String held, String found) =>
            held.isEmpty && found.isNotEmpty ? found : null;
        final links = addLinks(p.links, r.links);
        final edit = PersonEdit(
          bio: fill(p.bio, r.bio),
          born: fill(p.born, r.born),
          died: fill(p.died, r.died),
          links: links == p.links ? null : links,
        );
        if (edit.toJson().isNotEmpty) await server.save(id, edit);
        if (p.image.isEmpty && r.portrait.isNotEmpty) {
          final bytes = await read?.call(r.portrait);
          if (bytes != null) {
            await server.uploadPortrait(id, bytes, r.portrait);
          }
        }
        if (p.signature.isEmpty && r.signature.isNotEmpty) {
          final bytes = await read?.call(r.signature);
          if (bytes != null) {
            await server.uploadSignature(
              id,
              bytes,
              'signature.${r.signature.split('.').last}',
              source: 'wikidata',
            );
          }
        }
        await put(r.copyWith(serverId: id, unsent: false));
      } on ServerException catch (e) {
        if (phoneShouldTry(e)) return;
        await dropped?.call([
          RefusedWrite(
            method: 'PUT',
            path: '/people/id/${r.serverId}',
            name: r.name,
            reason: e.detail.isNotEmpty ? e.detail : e.message,
            status: e.status,
          ),
        ]);
        await put(r.copyWith(unsent: false));
      }
    }
  }
}
