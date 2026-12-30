/// Which person is meant, for the lookups this phone makes itself (ADR-0164): the server's rule
/// (internal/httpapi/person_choice.go) over the phone's own library, the questions it raises and the "None of these"
/// answers kept on the phone, and what was answered here told to the server when it can be.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/offline_writes.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../people/choices.dart';
import '../people/people_service.dart';
import 'check.dart' show LocalCovers;
import 'kept_people.dart';
import 'lookup_http.dart';
import 'lookups.dart';
import 'namesakes.dart';
import 'people.dart';
import 'pictures.dart';

/// The names in one credit ("Ann, Bo and Cy"), whole and each.
Iterable<String> _namesIn(String credit) => [
  credit,
  ...credit.split(RegExp(r'[,;&]| and ')),
];

/// Whether [credit] names [name], as one of several or alone. A part of a name is not the name.
bool creditNames(String credit, String name) {
  final wanted = foldPersonName(name);
  return wanted.isNotEmpty &&
      _namesIn(credit).any((n) => foldPersonName(n) == wanted);
}

/// The works on this phone that credit [name], each with what the name is to it, the role [kind] first.
Future<List<ChoiceWork>> creditedWorks(
  LibraryStore library,
  String name,
  String kind,
) async {
  final out = <ChoiceWork>[];
  for (final w in await library.works()) {
    final role = creditNames(w.creator, name)
        ? switch (w.kind) {
            WorkKind.book => 'author',
            WorkKind.game => 'studio',
            _ => 'director',
          }
        : w.details.cast.any((c) => creditNames(c.actor, name))
        ? 'actor'
        : creditNames(w.details.publisher, name)
        ? 'publisher'
        : '';
    if (role.isEmpty) continue;
    // an actor's lines are the ones said by a part the cast gives them: a quote here names who is speaking
    List<Quote>? theirs;
    if (role == 'actor') {
      final parts = [
        for (final c in w.details.cast)
          if (creditNames(c.actor, name) && c.character.isNotEmpty) c.character,
      ];
      theirs = [
        for (final q in await library.quotes(workId: w.id))
          if (creditNames(q.speaker, name) ||
              parts.any((p) => creditNames(q.speaker, p)))
            q,
      ];
    }
    final first = theirs ?? await library.quotes(workId: w.id, limit: 1);
    out.add(
      ChoiceWork(
        kind: w.kind == WorkKind.book ? 'book' : 'movie',
        id: w.id,
        title: w.title,
        mediaType: switch (w.kind) {
          WorkKind.book => '',
          WorkKind.show => 'show',
          WorkKind.game => 'game',
          _ => 'movie',
        },
        role: role,
        cover: w.cover,
        quotes: theirs?.length ?? await library.countQuotes(workId: w.id),
        quote: first.firstOrNull?.text ?? '',
      ),
    );
  }
  // a speaker's loose quotes, one entry per titled work and one for the rest
  final loose = <String, List<Quote>>{};
  for (final q in await library.quotes(standalone: true)) {
    if (creditNames(q.speaker, name)) {
      (loose[q.kindFields.workTitle] ??= []).add(q);
    }
  }
  for (final e in loose.entries) {
    out.add(
      ChoiceWork(
        kind: 'quote',
        id: e.value.first.id,
        title: e.key,
        role: 'speaker',
        quotes: e.value.length,
        quote: e.value.first.text,
      ),
    );
  }
  return [
    ...out.where((w) => w.role == kind),
    ...out.where((w) => w.role != kind),
  ];
}

/// One person a question offers: what the screen shows, and what picking them writes.
class _Offered {
  _Offered(this.view, this.found);

  final ChoiceOption view;
  final Candidate found;

  Map<String, Object?> toJson() => {
    'view': view.toJson(),
    'found': found.toJson(),
  };

  static _Offered? fromJson(Object? j) {
    if (j is! Map) return null;
    final view = ChoiceOption.fromJson(j['view']);
    final found = Candidate.fromJson(j['found']);
    return view == null || found == null ? null : _Offered(view, found);
  }
}

/// A question, or what was answered to one, as this phone keeps it.
class _Question {
  _Question({
    required this.id,
    required this.name,
    required this.kind,
    this.serverId = 0,
    this.state = 'waiting',
    this.works = const [],
    this.options = const [],
    this.link = '',
    this.identity = const {},
    this.again = false,
    this.told = false,
  });

  final int id;
  final String name, kind;
  int serverId;

  /// 'waiting', 'none' ("None of these") or 'picked' (answered here and not yet told to the server).
  String state;
  List<ChoiceWork> works;
  List<_Offered> options;

  /// The address of the person picked, and their id in each source.
  String link;
  Map<String, String> identity;

  /// The reader asked for it ("Not this person?"), so their answer takes the place of what a record says.
  final bool again;

  /// The server has been told the answer.
  bool told;

  bool get stops =>
      state == 'none' || (state == 'waiting' && options.isNotEmpty);

  ChoiceRef get ref => ChoiceRef(id: id, state: state, options: options.length);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'server_id': serverId,
    'state': state,
    'works': [for (final w in works) w.toJson()],
    'options': [for (final o in options) o.toJson()],
    'link': link,
    'identity': identity,
    'again': again,
    'told': told,
  };

  static _Question? fromJson(Object? j) {
    if (j is! Map || j['id'] is! int || '${j['name'] ?? ''}'.isEmpty) {
      return null;
    }
    final identity = j['identity'];
    return _Question(
      id: j['id'] as int,
      name: '${j['name']}',
      kind: '${j['kind'] ?? 'author'}',
      serverId: j['server_id'] is int ? j['server_id'] as int : 0,
      state: '${j['state'] ?? 'waiting'}',
      works: [
        if (j['works'] is List)
          for (final w in j['works'] as List) ?ChoiceWork.fromJson(w),
      ],
      options: [
        if (j['options'] is List)
          for (final o in j['options'] as List) ?_Offered.fromJson(o),
      ],
      link: '${j['link'] ?? ''}',
      identity: {
        if (identity is Map)
          for (final e in identity.entries) '${e.key}': '${e.value}',
      },
      again: j['again'] == true,
      told: j['told'] == true,
    );
  }
}

/// The phone's own questions, one a name, in one file.
class PhoneChoices extends ChangeNotifier implements PeopleChoices {
  PhoneChoices(
    this.phone,
    this.library, {
    required this.kept,
    this.covers,
    this.discard,
    this.file,
    this.send,
  }) {
    ready = _read();
  }

  final PhoneLookups phone;
  final LibraryStore library;
  final KeptPeople kept;
  final LocalCovers? covers;

  /// Removes a picture kept for an option that was not picked.
  final Future<void> Function(String name)? discard;

  final Future<File> Function()? file;

  /// Tells the server what was answered here, where it can be.
  Future<void> Function()? send;

  late final Future<void> ready;
  final _rows = <String, _Question>{};

  /// The questions "Not this person?" raised about someone already identified: they are answered or left, and are
  /// never listed, never in the way of a lookup and never written down.
  final _asked = <String, _Question>{};
  int _last = 0;

  Future<void> _read() async {
    final at = file;
    if (at == null) return;
    try {
      final f = await at();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is! List) return;
      for (final x in j) {
        final q = _Question.fromJson(x);
        if (q == null) continue;
        _rows[foldPersonName(q.name)] = q;
        if (q.id > _last) _last = q.id;
      }
      notifyListeners();
    } on Object {
      // a damaged file: the questions are raised again by the next lookup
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
        jsonEncode([for (final q in _rows.values) q.toJson()]),
        flush: true,
      );
      await tmp.rename(f.path);
    } on FileSystemException {
      // kept in memory for this run
    }
  }

  /// The pairing ended: what was asked for that account goes with it.
  Future<void> clear() async {
    await ready;
    for (final q in [..._rows.values, ..._asked.values]) {
      await _discard(q.options);
    }
    _rows.clear();
    _asked.clear();
    await _write();
  }

  Future<void> _discard(List<_Offered> options, {Set<String>? but}) async {
    for (final o in options) {
      for (final f in [o.view.image, o.view.signature]) {
        if (f.isNotEmpty && !(but?.contains(f) ?? false)) {
          await discard?.call(f);
        }
      }
    }
  }

  /// Whether there is anything to show in the list.
  bool get hasWaiting =>
      _rows.values.any((q) => q.state == 'waiting' && q.options.isNotEmpty);

  /// How many answers the server has not been told.
  int get untold =>
      _rows.values.where((q) => q.state != 'waiting' && !q.told).length;

  @override
  Listenable get changes => this;

  @override
  bool get offeredNow => hasWaiting;

  @override
  Future<bool> offered() async {
    await ready;
    return hasWaiting;
  }

  @override
  Future<List<ChoiceRow>> waiting() async {
    await ready;
    return [
      for (final q in _rows.values)
        if (q.state == 'waiting' && q.options.isNotEmpty)
          ChoiceRow(
            key: (id: q.id, onPhone: true),
            name: q.name,
            kind: q.kind,
            personId: q.serverId,
            options: q.options.length,
            work: q.works.firstOrNull,
          ),
    ];
  }

  List<String> _linkKinds(String kind) => familyOf(kind) == PersonFamily.company
      ? const ['wikipedia', 'wikidata']
      : [
          'wikipedia',
          'wikidata',
          'openlibrary',
          if (phone.tmdb != null) 'tmdb',
        ];

  Choice _detail(_Question q) => Choice(
    key: (id: q.id, onPhone: true),
    name: q.name,
    kind: q.kind,
    state: q.state == 'none' ? 'none' : 'waiting',
    personId: q.serverId,
    options: [for (final o in q.options) o.view],
    works: q.works,
    linkKinds: _linkKinds(q.kind),
  );

  _Question? _byId(int id) => _rows.values
      .followedBy(_asked.values)
      .where((q) => q.id == id)
      .firstOrNull;

  @override
  Future<Choice?> choice(ChoiceKey key) async {
    await ready;
    await phone.ready();
    final q = _byId(key.id);
    return q == null || q.state == 'picked' ? null : _detail(q);
  }

  @override
  Future<ChoiceKey?> waitingOnPhone(String name) async {
    await ready;
    final q = _rows[foldPersonName(name)];
    return q != null && q.state == 'waiting' && q.options.isNotEmpty
        ? (id: q.id, onPhone: true)
        : null;
  }

  // this phone's own answers are taken at once
  @override
  bool queued(ChoiceKey key) => false;

  // ---- the rule ----

  /// What a by-name lookup of [name] as [kind] may fill, by the server's rule. [record] is the server's record of the
  /// name as last read. Throws [ChoiceAsked] where several people share the name and nothing settles which, or a
  /// question already stands; [LookupProblem] where a source could not be asked.
  Future<FoundPerson> resolve(
    String kind,
    String name, {
    int serverId = 0,
    PersonDetail? record,
  }) async {
    await ready;
    final q = _rows[foldPersonName(name)];
    if (q != null && q.stops) {
      throw ChoiceAsked(q.ref, name: name, onPhone: true);
    }
    final asked = record?.choice;
    if (asked != null) throw ChoiceAsked(asked, name: name);
    final works = await creditedWorks(library, name, kind);
    final books = [
      for (final w in works)
        if (w.kind == 'book') w.title,
    ];
    Future<FoundPerson> ordinary() => findPerson(phone, kind, name, books);
    await phone.ready();
    // without its key an actor or a studio gets nothing by name, so there is nothing to ask about either
    final family = familyOf(kind);
    if ((family == PersonFamily.screen && phone.tmdb == null) ||
        (family == PersonFamily.company && phone.igdb == null)) {
      return ordinary();
    }
    final people = await _search(kind, name);
    // a record that says who it is may only be filled from that person, whatever else has the name
    final identity = q?.state == 'picked'
        ? q!.identity
        : record != null && record.sourceId.isNotEmpty
        ? {record.source: record.sourceId}
        : null;
    if (identity != null && identity.isNotEmpty) {
      final same = people
          .where(
            (p) => identity.entries.any((e) => p.isIdentity(e.key, e.value)),
          )
          .firstOrNull;
      return same == null
          ? const FoundPerson()
          : _fill(same, kind, name, books);
    }
    if (people.isEmpty) return ordinary();
    final settled = settlePeople(people, [
      for (final w in works)
        if (w.title.isNotEmpty) w.title,
    ]);
    final one = settled.one;
    if (one != null) return _fill(one, kind, name, books);
    final raised = await _raise(kind, name, serverId, settled.ask, works);
    throw ChoiceAsked(raised.ref, name: name, onPhone: true);
  }

  Future<List<Candidate>> _search(String kind, String name) async {
    try {
      return await searchPeople(phone, kind, name);
    } on LookupError catch (e) {
      throw lookupProblemOf(e, kind);
    }
  }

  /// The links a record of [kind] takes from [c]: its Wikidata page only where a speaker's always has, or where there
  /// is no other page.
  Map<String, String> _links(Candidate c, String kind) => {
    for (final e in c.links.entries)
      if (e.key != 'wikidata' || kind == 'speaker' || c.links.length == 1)
        e.key: e.value,
  };

  FoundPerson _facts(Candidate c, String kind) {
    final company = familyOf(kind) == PersonFamily.company;
    return FoundPerson(
      bio: company ? '' : c.bio,
      born: company ? '' : c.born,
      died: company ? '' : c.died,
      links: _links(c, kind),
      portrait: c.image,
      signature: c.signature,
    );
  }

  /// What is written for the person settled on: the role's ordinary lookup of them where Open Library knows them, with
  /// what Wikidata says better.
  Future<FoundPerson> _fill(
    Candidate c,
    String kind,
    String name,
    List<String> books,
  ) async {
    final family = familyOf(kind);
    if (c.openLibrary.isEmpty ||
        (family != PersonFamily.book && family != PersonFamily.speaker)) {
      return _facts(c, kind);
    }
    final held = await findPerson(phone, kind, name, books, c.openLibrary);
    final more = _facts(c, kind);
    final witness =
        c.sources.contains('wikidata') || c.sources.contains('wikipedia');
    String better(String old, String found) =>
        old.isEmpty || (witness && found.isNotEmpty) ? found : old;
    return FoundPerson(
      bio: held.bio.isEmpty ? more.bio : held.bio,
      born: better(held.born, more.born),
      died: better(held.died, more.died),
      links: {...more.links, ...held.links},
      portrait: held.portrait.isEmpty ? more.portrait : held.portrait,
      signature: better(held.signature, more.signature),
    );
  }

  // ---- keeping a question ----

  Future<String> _keep(String url, String stem) async {
    final c = covers;
    if (c == null || url.isEmpty) return '';
    final got = await fetchCatalogueImage(phone.web, url, redirects: 4);
    if (got == null || got.$2 == 'svg') return '';
    return c.keepLocal(got.$1, '$stem.${got.$2}');
  }

  Future<_Question> _raise(
    String kind,
    String name,
    int serverId,
    List<Candidate> people,
    List<ChoiceWork> works, {
    bool again = false,
    bool quiet = false,
  }) async {
    final company = familyOf(kind) == PersonFamily.company;
    final options = <_Offered>[];
    for (final (i, p) in people.take(maxOptions).indexed) {
      options.add(
        _Offered(
          ChoiceOption(
            id: i + 1,
            name: p.name,
            born: company ? '' : p.born,
            died: company ? '' : p.died,
            founded: company ? p.founded : '',
            about: p.about,
            image: await _keep(p.image, 'portrait'),
            signature: await _keep(p.signature, 'signature'),
            works: p.works.take(maxOptionWorks).toList(),
            worksTotal: p.worksTotal,
            sources: p.sources,
          ),
          p,
        ),
      );
    }
    final key = foldPersonName(name);
    final into = quiet ? _asked : _rows;
    final old = into[key];
    if (old != null) await _discard(old.options);
    final q = _Question(
      id: ++_last,
      name: name,
      kind: kind,
      serverId: serverId > 0 ? serverId : old?.serverId ?? 0,
      works: works,
      options: options,
      again: again,
    );
    into[key] = q;
    if (!quiet) await _write();
    return q;
  }

  @override
  bool get canAskAgain => true;

  @override
  Future<Choice> askAgain({
    required int personId,
    required String name,
    required String kind,
    bool identified = false,
  }) async {
    await ready;
    final people = await _search(kind, name);
    final works = await creditedWorks(library, name, kind);
    await kept.ready;
    final standing = _rows[foldPersonName(name)];
    // asking again undoes nothing: what waited still waits and a "None of these" stands; about somebody already
    // identified it is only looking, and leaves nothing behind
    final waits =
        standing != null &&
        standing.state == 'waiting' &&
        standing.options.isNotEmpty;
    final quiet =
        !waits &&
        (identified ||
            standing?.state == 'none' ||
            standing?.state == 'picked' ||
            kept.find(name)?.isEmpty == false);
    return _detail(
      await _raise(
        kind,
        name,
        personId,
        namesakesOf(people, [
          for (final w in works)
            if (w.title.isNotEmpty) w.title,
        ]),
        works,
        again: true,
        quiet: quiet,
      ),
    );
  }

  @override
  Future<void> left(Choice choice) async {
    await ready;
    final key = foldPersonName(choice.name);
    final q = _asked[key];
    if (q == null || q.id != choice.key.id) return;
    _asked.remove(key);
    await _discard(q.options);
  }

  @override
  Future<ChoiceOutcome> answer(Choice choice, ChoiceAnswer answer) async {
    await ready;
    final q = _byId(choice.key.id);
    if (q == null) throw ServerException(tx('people.choice.gone'));
    switch (answer) {
      case NoneOfThese():
        await _discard(q.options);
        q
          ..state = 'none'
          ..options = const []
          ..told = false;
        // what was already known of them stays as it is
        await _stand(q);
        await send?.call();
        return ChoiceOutcome.none;
      case PickOption(:final option):
        final o = q.options.where((o) => o.view.id == option).firstOrNull;
        if (o == null) throw ServerException(tx('people.choice.gone'));
        await _take(q, o.found, o.view.image, o.view.signature);
        return ChoiceOutcome.picked;
      case PastedLink(:final link):
        await phone.ready();
        final ref = parsePersonLink(link);
        // a studio or publisher has no page on Open Library or TMDB to be read
        final kinds = _linkKinds(q.kind);
        if (ref == null ||
            (familyOf(q.kind) == PersonFamily.company &&
                !kinds.contains(ref.source))) {
          throw LookupProblem(linkKindWords(kinds));
        }
        final Candidate? found;
        try {
          found = await personByLink(phone, q.kind, ref);
        } on LookupError catch (e) {
          throw lookupProblemOf(e, q.kind);
        }
        if (found == null) {
          throw LookupProblem(
            tx(
              familyOf(q.kind) == PersonFamily.company
                  ? 'people.choice.error.not-a-company'
                  : 'people.choice.error.not-a-person',
            ),
          );
        }
        await _take(
          q,
          found,
          await _keep(found.image, 'portrait'),
          await _keep(found.signature, 'signature'),
        );
        return ChoiceOutcome.linked;
    }
  }

  /// [c] is who the name means: kept as what this phone knows of them, in place of anything found before.
  Future<void> _take(
    _Question q,
    Candidate c,
    String image,
    String signature,
  ) async {
    final company = familyOf(q.kind) == PersonFamily.company;
    await _discard(q.options, but: {image, signature});
    await _stand(q);
    q
      ..state = 'picked'
      ..options = const []
      ..told = false
      ..link = c.linkFor(q.kind)
      ..identity = {
        if (c.openLibrary.isNotEmpty) 'openlibrary': c.openLibrary,
        if (c.wikidata.isNotEmpty) 'wikidata': c.wikidata,
        if (c.tmdb.isNotEmpty) 'tmdb': c.tmdb,
        if (c.igdb.isNotEmpty) 'igdb': c.igdb,
      };
    await kept.ready;
    final first = kept.find(q.name) == null;
    await kept.put(
      KeptPerson(
        first: first,
        name: q.name,
        kind: q.kind,
        serverId: q.serverId,
        bio: company ? '' : c.bio,
        born: company ? '' : c.born,
        died: company ? '' : c.died,
        links: _links(c, q.kind),
        portrait: image,
        signature: signature,
        chosen: true,
      ),
    );
    await _write();
    await send?.call();
  }

  /// An answered question takes the name's place, whether or not it was listed while it waited.
  Future<void> _stand(_Question q) async {
    final key = foldPersonName(q.name);
    if (_asked[key] != q) return;
    _asked.remove(key);
    final old = _rows[key];
    if (old != null) await _discard(old.options);
    _rows[key] = q;
  }

  // ---- the two sides ----

  /// The server's question about [name] was answered here: this phone asks nothing more of it, keeps a "None of
  /// these" so its own lookups keep to it, and drops what it had found by the name alone.
  Future<void> answeredOnServer(Choice q, ChoiceAnswer answer) async {
    await ready;
    final key = foldPersonName(q.name);
    final old = _rows.remove(key);
    if (old != null) await _discard(old.options);
    if (answer is NoneOfThese) {
      _rows[key] = _Question(
        id: ++_last,
        name: q.name,
        kind: q.kind,
        serverId: q.personId,
        state: 'none',
        told: true,
      );
    } else {
      // the server's record says who they are now; what was found by name alone gives way to it
      await kept.remove(q.name);
    }
    await _write();
  }

  Future<void> _drop(_Question q) async {
    await _discard(q.options);
    _rows.remove(foldPersonName(q.name));
    await _write();
  }

  Future<void>? _sending;

  /// Settles this phone's questions with a server that keeps its own: an answer given here is given there too, and a
  /// question the server has answered or asks itself is no longer asked here. One it refuses is told to [dropped].
  Future<void> sendTo(
    PeopleService server,
    ServerChoices choices, {
    Future<void> Function(List<RefusedWrite>)? dropped,
  }) => _sending ??= _sendTo(
    server,
    choices,
    dropped,
  ).whenComplete(() => _sending = null);

  Future<void> _sendTo(
    PeopleService server,
    ServerChoices choices,
    Future<void> Function(List<RefusedWrite>)? dropped,
  ) async {
    await ready;
    if (!server.available || choices.supported != true || _rows.isEmpty) return;
    for (final q in [..._rows.values]) {
      if (q.told) continue;
      try {
        if (q.state == 'waiting') {
          await _reconcile(q, server, choices);
        } else {
          await _tell(q, server, choices);
        }
      } on ServerException catch (e) {
        if (phoneShouldTry(e)) return;
        q.told = true;
        await _write();
        await dropped?.call([
          RefusedWrite(
            method: 'POST',
            path: '/people/choices',
            name: q.name,
            reason: e.detail.isNotEmpty ? e.detail : e.message,
            status: e.status,
          ),
        ]);
      }
    }
  }

  Future<void> _reconcile(
    _Question q,
    PeopleService server,
    ServerChoices choices,
  ) async {
    final theirs = await readLive(choices.waiting);
    final name = foldPersonName(q.name);
    if (theirs.any((r) => foldPersonName(r.name) == name)) return _drop(q);
    if (q.serverId <= 0 || q.again) return;
    final p = await readLive(() => server.person(q.serverId));
    if (p == null) return;
    if (p.sourceId.isNotEmpty) return _drop(q);
    if (p.choice?.state == 'none') {
      await _discard(q.options);
      q
        ..state = 'none'
        ..options = const []
        ..told = true;
      await _write();
    }
  }

  Future<void> _tell(
    _Question q,
    PeopleService server,
    ServerChoices choices,
  ) async {
    final id = q.serverId > 0
        ? q.serverId
        : await server.ensure(q.kind, q.name);
    if (id <= 0) return;
    final p = await readLive(() => server.person(id));
    if (p == null) return;
    // somebody said who this is while the phone was away: theirs stands, unless the reader asked again here
    if (p.sourceId.isNotEmpty && p.choice == null && !q.again) {
      await kept.remove(q.name);
      return _drop(q);
    }
    final none = q.state == 'none';
    if (!none && q.link.isEmpty) {
      // nothing the server can read a person from: what was found is filed into its gaps like any lookup
      return _drop(q);
    }
    final standing = p.choice;
    final asked = standing != null
        ? standing.id
        : (await choices.askAgain(
            personId: id,
            name: q.name,
            kind: q.kind,
          )).key.id;
    await choices.answer(
      Choice(
        key: (id: asked, onPhone: false),
        name: q.name,
        kind: q.kind,
        personId: id,
      ),
      none ? const NoneOfThese() : PastedLink(q.link),
    );
    if (none) {
      q
        ..serverId = id
        ..told = true;
      await _write();
    } else {
      await kept.remove(q.name);
      await _drop(q);
    }
  }
}

/// The questions of both sides as one list: the server's, and this phone's beside them.
class AppChoices extends ChangeNotifier implements PeopleChoices {
  AppChoices(this.server, this.phone) {
    server.addListener(notifyListeners);
    phone?.addListener(notifyListeners);
  }

  final ServerChoices server;
  final PhoneChoices? phone;

  @override
  void dispose() {
    server.removeListener(notifyListeners);
    phone?.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  Listenable get changes => this;

  // with no server at all the phone's lookups are the only ones, and they can raise a question
  @override
  bool get offeredNow =>
      server.offeredNow ||
      (phone != null && (!server.paired || phone!.hasWaiting));

  @override
  Future<bool> offered() async =>
      offeredNow || await server.offered() || (await phone?.offered() ?? false);

  @override
  Future<List<ChoiceRow>> waiting() async {
    final mine = await phone?.waiting() ?? const <ChoiceRow>[];
    List<ChoiceRow> theirs;
    try {
      theirs = await server.waiting();
    } on ServerException {
      if (mine.isEmpty) rethrow;
      theirs = const [];
    }
    final named = {for (final r in theirs) foldPersonName(r.name)};
    return [
      ...theirs,
      for (final r in mine)
        if (!named.contains(foldPersonName(r.name))) r,
    ];
  }

  @override
  Future<ChoiceKey?> waitingOnPhone(String name) async =>
      phone?.waitingOnPhone(name);

  @override
  bool queued(ChoiceKey key) => server.queued(key);

  @override
  Future<Choice?> choice(ChoiceKey key) async =>
      key.onPhone ? phone?.choice(key) : server.choice(key);

  @override
  bool get canAskAgain =>
      server.canAskAgain || (phone != null && !server.paired);

  @override
  Future<Choice> askAgain({
    required int personId,
    required String name,
    required String kind,
    bool identified = false,
  }) async {
    final p = phone;
    if (server.paired && personId > 0) {
      try {
        return await server.askAgain(
          personId: personId,
          name: name,
          kind: kind,
        );
      } on ServerException catch (e) {
        if (p == null || !phoneShouldTry(e)) rethrow;
      }
    }
    if (p == null) throw ServerException(tx('app.anthologies.not_paired'));
    return p.askAgain(
      personId: personId,
      name: name,
      kind: kind,
      identified: identified,
    );
  }

  @override
  Future<void> left(Choice choice) async {
    if (choice.key.onPhone) await phone?.left(choice);
  }

  @override
  Future<ChoiceOutcome> answer(Choice choice, ChoiceAnswer answer) async {
    final p = phone;
    if (choice.key.onPhone) {
      if (p == null) throw ServerException(tx('people.choice.gone'));
      return p.answer(choice, answer);
    }
    final said = await server.answer(choice, answer);
    await p?.answeredOnServer(choice, answer);
    return said;
  }
}
