/// The people pages' lookups, asking the paired server first and this phone when there is no server, or it cannot be
/// reached, or it fails (ADR-0156, ADR-0157). A server that answers, "nothing found" included, has the last word.
/// Where several people share a name and nothing settles which, the phone asks as the server does (ADR-0164).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../people/people_service.dart';
import '../widgets/outcome.dart';
import 'check.dart' show LocalCovers;
import 'kept_people.dart';
import 'lookups.dart';
import 'phone_choices.dart';
import 'pictures.dart';

/// Who a page is about, when there may be no record to ask about.
abstract class PersonLookups {
  /// Told whenever what is kept changes.
  Listenable get changes;

  /// What this phone looked up about [name], or null.
  KeptPerson? kept(String name);

  /// The role [name] has in the library on this phone, which decides where they are looked for.
  Future<String> roleOf(String name, String otherwise);

  /// Looks [name] up and keeps what was found, returning the names of what that filled on the page. Throws
  /// [NothingFound] when no source has anything, a [LookupProblem] when one could not be asked, and [ChoiceAsked]
  /// when several people share the name and the reader has to say which.
  Future<List<String>> lookUp(String kind, String name, {int serverId = 0});

  /// Their signature, shown to the reader before it is kept; null when none was found.
  Future<Uint8List?> findSignature(String kind, String name);

  Future<void> keepSignature(
    String kind,
    String name,
    Uint8List bytes, {
    int serverId = 0,
  });

  /// Takes away what this phone looked up about [name].
  Future<void> forget(String name);
}

/// [PeopleService] with fetching and signatures also done by this phone.
class FallbackPeopleService
    implements PeopleService, PersonLookups, PhoneLooks {
  FallbackPeopleService(
    this.server,
    this.phone,
    this.people, {
    required this.library,
    this.covers,
    this.send,
    PhoneChoices? choices,
  }) : choices =
           choices ??
           PhoneChoices(phone, library, kept: people, covers: covers);

  final PeopleService server;
  final PhoneLookups phone;
  final KeptPeople people;
  final LibraryStore library;
  final LocalCovers? covers;

  /// This phone's questions of who a name means.
  final PhoneChoices choices;

  /// Files what was kept on the server, where it can be.
  final Future<void> Function()? send;

  /// Whom each record the pages read is, for a lookup when the server then cannot do it.
  final _who = <int, ({String name, String kind})>{};

  /// The server's own record of each, as last read: what a lookup of this phone's is measured against.
  final _held = <int, PersonDetail>{};
  bool _byPhone = false;

  @override
  bool get available => server.available;
  @override
  bool get foundByPhone => _byPhone;
  @override
  String get warning => '';
  @override
  Listenable get changes => people;

  @override
  KeptPerson? kept(String name) => people.find(name);

  @override
  Future<String> roleOf(String name, String otherwise) async {
    final works = await library.works();
    bool made(WorkKind k) =>
        works.any((w) => w.kind == k && creditNames(w.creator, name));
    if (made(WorkKind.book)) return 'author';
    if (made(WorkKind.game)) return 'studio';
    if (made(WorkKind.film) || made(WorkKind.show)) return 'director';
    if (works.any(
      (w) => w.details.cast.any((c) => creditNames(c.actor, name)),
    )) {
      return 'actor';
    }
    if (works.any((w) => creditNames(w.details.publisher, name))) {
      return 'publisher';
    }
    return otherwise;
  }

  Future<String> _keepPicture(String url, String name) async {
    final c = covers;
    if (c == null || url.isEmpty) return '';
    // a Commons file address redirects on its own site before it is served
    final got = await fetchCatalogueImage(phone.web, url, redirects: 4);
    if (got == null || got.$2 == 'svg') return '';
    return c.keepLocal(got.$1, '$name.${got.$2}');
  }

  @override
  Future<List<String>> lookUp(
    String kind,
    String name, {
    int serverId = 0,
  }) async {
    final found = await choices.resolve(
      kind,
      name,
      serverId: serverId,
      record: _held[serverId],
    );
    final portrait = await _keepPicture(found.portrait, 'portrait');
    final signature = await _keepPicture(found.signature, 'signature');
    if (found.isEmpty) {
      throw NothingFound(tx('app.lookup.person_none', {'name': name}));
    }
    await people.ready;
    final kept = people.find(name);
    final old = kept ?? KeptPerson(name: name, kind: kind);
    String newer(String a, String b) => a.isEmpty ? b : a;
    final next = old.copyWith(
      serverId: serverId > 0 ? serverId : null,
      bio: newer(found.bio, old.bio),
      born: newer(found.born, old.born),
      died: newer(found.died, old.died),
      links: {...old.links, ...found.links},
      portrait: newer(portrait, old.portrait),
      signature: newer(signature, old.signature),
      unsent: true,
      // asked for again: what was found now is shown again
      decided: old.decided.difference({
        if (portrait.isNotEmpty) 'portrait',
        if (signature.isNotEmpty) 'signature',
      }),
    );
    final record = _held[serverId];
    // what the page drew before, and what it draws now
    PersonDetail? drawn(KeptPerson? k) =>
        record == null ? k?.asDetail() : k?.over(record) ?? record;
    final filled = filledOnPerson(
      drawn(kept),
      drawn(next)!,
      newPicturesOnly: true,
    );
    await people.put(next);
    await send?.call();
    return filled;
  }

  @override
  Future<Uint8List?> findSignature(String kind, String name) =>
      _findSignature(kind, name, null);

  Future<Uint8List?> _findSignature(
    String kind,
    String name,
    PersonDetail? record,
  ) async {
    // only Open Library's way to an author has one (the server's rule)
    if (const {'actor', 'director', 'studio', 'publisher'}.contains(kind)) {
      return null;
    }
    final found = await choices.resolve(kind, name, record: record);
    if (found.signature.isEmpty) return null;
    final got = await fetchCatalogueImage(
      phone.web,
      found.signature,
      redirects: 4,
    );
    return got == null || got.$2 == 'svg' ? null : got.$1;
  }

  @override
  Future<void> keepSignature(
    String kind,
    String name,
    Uint8List bytes, {
    int serverId = 0,
  }) async {
    final c = covers;
    if (c == null) return;
    final file = await c.keepLocal(bytes, 'signature.png');
    await people.ready;
    final old = people.find(name) ?? KeptPerson(name: name, kind: kind);
    await people.put(
      old.copyWith(
        serverId: serverId > 0 ? serverId : null,
        signature: file,
        unsent: true,
        decided: old.decided.difference(const {'signature'}),
      ),
    );
    await send?.call();
  }

  @override
  Future<void> forget(String name) => people.remove(name);

  /// The role the server's own fetch would resolve [p] as: the first of its roles by name, and a game's "director" is
  /// its studio (person_fetch.go).
  static String _kindOf(PersonDetail p) {
    final roles = [...p.kinds]..sort();
    final first = roles.firstOrNull ?? 'author';
    return first == 'director' &&
            p.credits.any((c) => c.mediaType == 'game' && c.role == 'director')
        ? 'studio'
        : first;
  }

  @override
  Future<PersonDetail?> person(int id) async {
    final p = await server.person(id);
    if (p == null) return null;
    _who[id] = (name: p.name, kind: _kindOf(p));
    _held[id] = p;
    await people.ready;
    return people.find(p.name)?.over(p) ?? p;
  }

  @override
  Future<CharacterDetail?> character(int id) => server.character(id);

  @override
  Future<String> fetch(int id) async {
    _byPhone = false;
    try {
      return await server.fetch(id);
    } on ServerException catch (e) {
      final who = _who[id];
      if (who == null || !phoneShouldTry(e)) rethrow;
      _byPhone = true;
      try {
        return fetchedWords(await lookUp(who.kind, who.name, serverId: id));
      } on NothingFound {
        return fetchedWords(const []);
      }
    }
  }

  /// The reader decided these [fields] of record [id]: what this phone found for it must not come back over that,
  /// and somebody they picked here does not take their place.
  Future<void> _decided(
    int id,
    Set<String> fields,
    KeptPerson Function(KeptPerson) without,
  ) async {
    final name = _who[id]?.name;
    if (name == null) return;
    await people.ready;
    final kept = people.find(name);
    if (kept != null) {
      await people.put(
        without(kept).copyWith(decided: {...kept.decided, ...fields}),
      );
    }
  }

  @override
  Future<PersonDetail?> save(int id, PersonEdit edit) async {
    final p = await server.save(id, edit);
    await _decided(
      id,
      {
        if (edit.bio != null) 'bio',
        if (edit.born != null) 'born',
        if (edit.died != null) 'died',
        if (edit.links != null) 'links',
      },
      (k) => k.copyWith(
        bio: edit.bio == null ? null : '',
        born: edit.born == null ? null : '',
        died: edit.died == null ? null : '',
        links: edit.links == null ? null : const {},
      ),
    );
    return p;
  }

  @override
  Future<void> uploadPortrait(int id, Uint8List bytes, String fileName) async {
    await server.uploadPortrait(id, bytes, fileName);
    await _decided(id, {'portrait'}, (k) => k.copyWith(portrait: ''));
  }

  @override
  Future<void> setPortraitFromLink(int id, String url) async {
    await server.setPortraitFromLink(id, url);
    await _decided(id, {'portrait'}, (k) => k.copyWith(portrait: ''));
  }

  @override
  Future<void> clearPortrait(int id) async {
    await server.clearPortrait(id);
    await _decided(id, {'portrait'}, (k) => k.copyWith(portrait: ''));
  }

  @override
  Future<void> uploadSignature(
    int id,
    Uint8List bytes,
    String fileName, {
    String source = '',
  }) async {
    _byPhone = false;
    try {
      await server.uploadSignature(id, bytes, fileName, source: source);
    } on ServerException catch (e) {
      // one looked up is kept and sent later; the reader's own file is not ours to queue
      final who = _who[id];
      if (who == null || source != 'wikidata' || !phoneShouldTry(e)) rethrow;
      await keepSignature(who.kind, who.name, bytes, serverId: id);
      _byPhone = true;
      return;
    }
    await _decided(id, {'signature'}, (k) => k.copyWith(signature: ''));
  }

  @override
  Future<Uint8List?> lookUpSignature(int id) async {
    _byPhone = false;
    try {
      return await server.lookUpSignature(id);
    } on ServerException catch (e) {
      final who = _who[id];
      if (who == null || !phoneShouldTry(e)) rethrow;
      _byPhone = true;
      return _findSignature(who.kind, who.name, _held[id]);
    }
  }

  @override
  Future<void> clearSignature(int id) async {
    await server.clearSignature(id);
    await _decided(id, {'signature'}, (k) => k.copyWith(signature: ''));
  }

  @override
  Future<int> ensure(String kind, String name) async {
    final id = await server.ensure(kind, name);
    if (id > 0) _who[id] = (name: name, kind: kind);
    return id;
  }
}
