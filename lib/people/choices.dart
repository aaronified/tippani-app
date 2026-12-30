/// Which person is meant, where several share a name (ADR-0164; the server's ADR-0995). The paired server keeps the
/// questions it raised, and this phone keeps the ones its own lookups raised; both are answered on one screen.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/offline_writes.dart';
import '../api/server_call.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';

/// What a server lists when it can keep these questions.
const choicesFeature = 'person-choices';

int _int(Object? v) => v is num ? v.toInt() : 0;
String _str(Object? v) => v is String ? v : '';
List<String> _strings(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is String && x.isNotEmpty) x,
];
List<T> _list<T>(Object? v, T? Function(Object?) from) => [
  if (v is List)
    for (final x in v) ?from(x),
];

/// A question's address: the server's id for it, or this phone's.
typedef ChoiceKey = ({int id, bool onPhone});

/// A standing question as a lookup mentions it: waiting to be answered, or answered "None of these".
class ChoiceRef {
  const ChoiceRef({required this.id, required this.state, this.options = 0});

  final int id;
  final String state;
  final int options;

  bool get waiting => state == 'waiting';

  static ChoiceRef? fromJson(Object? j) {
    if (j is! Map) return null;
    final state = _str(j['state']);
    if (state.isEmpty) return null;
    return ChoiceRef(
      id: _int(j['id']),
      state: state,
      options: _int(j['options']),
    );
  }
}

/// A lookup stopped at a question: there is nothing to fill until it is answered.
class ChoiceAsked implements Exception {
  const ChoiceAsked(this.ref, {required this.name, this.onPhone = false});

  final ChoiceRef ref;
  final String name;
  final bool onPhone;

  ChoiceKey get key => (id: ref.id, onPhone: onPhone);
}

/// One of the reader's works that credits the name in question.
class ChoiceWork {
  const ChoiceWork({
    required this.kind,
    required this.title,
    required this.role,
    this.id = 0,
    this.mediaType = '',
    this.cover = '',
    this.quotes = 0,
    this.quote = '',
  });

  /// 'book', 'movie' (any screen work) or 'quote' (a loose quote).
  final String kind;
  final int id;
  final String title, mediaType, role;

  /// The picture's file name, '' for none.
  final String cover;
  final int quotes;
  final String quote;

  static ChoiceWork? fromJson(Object? j) {
    if (j is! Map) return null;
    return ChoiceWork(
      kind: _str(j['kind']),
      id: _int(j['id']),
      title: _str(j['title']),
      mediaType: _str(j['media_type']),
      role: _str(j['role']),
      cover: _str(j['cover']),
      quotes: _int(j['quotes']),
      quote: _str(j['quote']),
    );
  }

  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': id,
    'title': title,
    'media_type': mediaType,
    'role': role,
    'cover': cover,
    'quotes': quotes,
    'quote': quote,
  };
}

/// One person, or one company, the name may mean: whatever of these the sources have.
class ChoiceOption {
  const ChoiceOption({
    required this.id,
    required this.name,
    this.born = '',
    this.died = '',
    this.founded = '',
    this.about = '',
    this.image = '',
    this.signature = '',
    this.works = const [],
    this.worksTotal = 0,
    this.sources = const [],
  });

  final int id;
  final String name, born, died, founded, about;

  /// Picture file names, '' for none.
  final String image, signature;
  final List<String> works;
  final int worksTotal;
  final List<String> sources;

  static ChoiceOption? fromJson(Object? j) {
    if (j is! Map) return null;
    return ChoiceOption(
      id: _int(j['id']),
      name: _str(j['name']),
      born: _str(j['born']),
      died: _str(j['died']),
      founded: _str(j['founded']),
      about: _str(j['about']),
      image: _str(j['image']),
      signature: _str(j['signature']),
      works: _strings(j['works']),
      worksTotal: _int(j['works_total']),
      sources: _strings(j['sources']),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'born': born,
    'died': died,
    'founded': founded,
    'about': about,
    'image': image,
    'signature': signature,
    'works': works,
    'works_total': worksTotal,
    'sources': sources,
  };
}

/// A question in full.
class Choice {
  const Choice({
    required this.key,
    required this.name,
    required this.kind,
    this.state = 'waiting',
    this.personId = 0,
    this.options = const [],
    this.works = const [],
    this.linkKinds = const [],
    this.filled = false,
    this.replaces = false,
  });

  final ChoiceKey key;
  final String name, kind, state;

  /// The record it is about, 0 where there is none yet.
  final int personId;
  final List<ChoiceOption> options;
  final List<ChoiceWork> works;

  /// The kinds of link a pasted address may be ('wikipedia', 'wikidata', 'openlibrary', 'tmdb').
  final List<String> linkKinds;

  /// The server's word on the record the answer is written on: that it already holds something, and that choosing
  /// writes over its biography or years. This phone's own questions say neither.
  final bool filled, replaces;

  static Choice? fromJson(Object? j) {
    if (j is! Map) return null;
    return Choice(
      key: (id: _int(j['id']), onPhone: false),
      name: _str(j['name']),
      kind: _str(j['kind']),
      state: _str(j['state']),
      personId: _int(j['person_id']),
      options: _list(j['options'], ChoiceOption.fromJson),
      works: _list(j['works'], ChoiceWork.fromJson),
      linkKinds: _strings(j['link_kinds']),
      filled: j['filled'] == true,
      replaces: j['replaces'] == true,
    );
  }
}

/// A row of the list of questions waiting.
class ChoiceRow {
  const ChoiceRow({
    required this.key,
    required this.name,
    required this.kind,
    this.personId = 0,
    this.options = 0,
    this.work,
  });

  final ChoiceKey key;
  final String name, kind;
  final int personId;
  final int options;
  final ChoiceWork? work;

  static ChoiceRow? fromJson(Object? j) {
    if (j is! Map) return null;
    return ChoiceRow(
      key: (id: _int(j['id']), onPhone: false),
      name: _str(j['name']),
      kind: _str(j['kind']),
      personId: _int(j['person_id']),
      options: _int(j['options']),
      work: ChoiceWork.fromJson(j['work']),
    );
  }
}

/// The words for a source.
String sourceWords(String slug) => switch (slug) {
  'tmdb' => 'TMDB',
  'igdb' => 'IGDB',
  'wikipedia' => 'Wikipedia',
  'wikidata' => 'Wikidata',
  'openlibrary' => 'Open Library',
  _ => slug,
};

/// "Wikipedia, Wikidata or Open Library", the kinds of link that can be read.
String linkSources(List<String> kinds) {
  final words = [for (final k in kinds) sourceWords(k)];
  return words.length < 2
      ? words.join()
      : tx('app.choices.either', {
          'a': words.sublist(0, words.length - 1).join(', '),
          'b': words.last,
        });
}

/// The sentence for a link that cannot be read: the server's own for a person, and for a company, which only [kinds]
/// of link can name, one naming just those.
String linkKindWords(List<String> kinds) =>
    kinds.isEmpty || kinds.contains('openlibrary')
    ? tx('people.choice.error.link-kind')
    : tx('app.choices.link_kind', {'sources': linkSources(kinds)});

/// Whether [detail] is the server refusing the kind of a pasted link.
bool _refusesKind(String detail) =>
    detail.startsWith('paste a ') && detail.endsWith(' link');

/// The reader's answer.
sealed class ChoiceAnswer {
  const ChoiceAnswer();
  Map<String, Object?> get body;
}

class PickOption extends ChoiceAnswer {
  const PickOption(this.option);
  final int option;
  @override
  Map<String, Object?> get body => {'option': option};
}

class NoneOfThese extends ChoiceAnswer {
  const NoneOfThese();
  @override
  Map<String, Object?> get body => const {'none': true};
}

class PastedLink extends ChoiceAnswer {
  const PastedLink(this.link);
  final String link;
  @override
  Map<String, Object?> get body => {'link': link};
}

/// What became of an answer.
enum ChoiceOutcome {
  picked,
  linked,
  none,

  /// "None of these" about a record that already has details: they stay.
  kept,

  /// Waiting on this phone for the server.
  queued,
}

/// The message a screen says for it.
String choiceOutcomeWords(ChoiceOutcome o) => switch (o) {
  ChoiceOutcome.picked => tx('people.choice.saved'),
  ChoiceOutcome.linked => tx('people.choice.saved-link'),
  ChoiceOutcome.none => tx('people.choice.left-blank'),
  ChoiceOutcome.kept => tx('people.choice.kept'),
  ChoiceOutcome.queued => tx('app.choices.queued'),
};

/// Where the questions are read and answered.
abstract interface class PeopleChoices {
  /// Told when a question is raised, answered or dropped.
  Listenable get changes;

  /// Whether the list of questions is offered at all, as far as is known without reading anything: not against a
  /// server too old to keep them, unless this phone has its own to show.
  bool get offeredNow;

  /// The same, after reading what the phone keeps.
  Future<bool> offered();

  /// The questions waiting.
  Future<List<ChoiceRow>> waiting();

  /// The question this phone itself holds about [name] and is still waiting on. The server's say so on the record.
  Future<ChoiceKey?> waitingOnPhone(String name);

  /// Whether the server's question [key] has been answered here and waits to be sent: it is not asked again.
  bool queued(ChoiceKey key);

  /// One question in full; null when it is no longer asked.
  Future<Choice?> choice(ChoiceKey key);

  /// Whether everybody of a name can be asked for again ("Not this person?").
  bool get canAskAgain;

  /// Asks for everybody of the name again, whatever was answered before. Takes a while. With [identified], the
  /// record already says who it is, so the question waits nowhere unless it was waiting already.
  Future<Choice> askAgain({
    required int personId,
    required String name,
    required String kind,
    bool identified = false,
  });

  /// The reader closed [choice] without answering it.
  Future<void> left(Choice choice);

  Future<ChoiceOutcome> answer(Choice choice, ChoiceAnswer answer);
}

/// The paired server's questions (`/people/choices`). Nothing is asked of a server that does not list
/// [choicesFeature], and with the server out of reach the phone's kept copy is read.
class ServerChoices extends ChangeNotifier implements PeopleChoices {
  ServerChoices(this._controller, {this.writes}) {
    writes?.pending.addListener(_sent);
  }

  final AppController _controller;

  /// Where an answer waits when the server cannot be reached.
  final OfflineWrites? writes;

  /// The questions seen with an answer still to send; once it has gone, the screens read their records again.
  final _unsent = <int>{};

  void _sent() {
    final gone = [
      for (final id in _unsent)
        if (!(writes?.hasPending(_answerPath(id)) ?? false)) id,
    ];
    if (gone.isEmpty) return;
    _unsent.removeAll(gone);
    notifyListeners();
  }

  @override
  void dispose() {
    writes?.pending.removeListener(_sent);
    super.dispose();
  }

  @override
  bool queued(ChoiceKey key) {
    final waits =
        !key.onPhone && (writes?.hasPending(_answerPath(key.id)) ?? false);
    if (waits) _unsent.add(key.id);
    return waits;
  }

  /// Whether the server keeps these questions; null while nothing has been heard from it.
  bool get paired => _controller.paired;

  bool? get supported => _controller.paired
      ? _controller.check?.capabilities?.has(choicesFeature)
      : false;

  @override
  Listenable get changes => this;

  @override
  bool get offeredNow => supported == true;

  @override
  Future<bool> offered() async =>
      offeredNow || (supported == null && (await waiting()).isNotEmpty);

  /// A read of the server's, or of the phone's copy of it while the server has not been heard from.
  Future<Object?> _read(String path) async {
    switch (supported) {
      case false:
        return null;
      case true:
        return serverCall<Object?>(_controller, (c) => c.getJson(path));
      case null:
        try {
          return await readFromPhone(
            () => serverCall<Object?>(_controller, (c) => c.getJson(path)),
          );
        } on ServerException {
          return null;
        }
    }
  }

  static String _answerPath(int id) => '/people/choices/$id/answer';

  @override
  Future<ChoiceKey?> waitingOnPhone(String name) async => null;

  @override
  Future<List<ChoiceRow>> waiting() async {
    final j = await _read('/people/choices');
    final rows = _list(j is Map ? j['choices'] : null, ChoiceRow.fromJson);
    // one answered here and not sent yet is not asked a second time
    return [
      for (final r in rows)
        if (!(writes?.hasPending(_answerPath(r.key.id)) ?? false)) r,
    ];
  }

  @override
  Future<Choice?> choice(ChoiceKey key) async {
    if (writes?.hasPending(_answerPath(key.id)) ?? false) return null;
    try {
      return Choice.fromJson(await _read('/people/choices/${key.id}'));
    } on ServerException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  @override
  bool get canAskAgain => supported == true;

  // the server keeps what it asked to itself
  @override
  Future<void> left(Choice choice) async {}

  @override
  Future<Choice> askAgain({
    required int personId,
    required String name,
    required String kind,
    bool identified = false,
  }) async {
    final q = await serverCall<Choice?>(
      _controller,
      (c) async => Choice.fromJson(
        await c.postJson(
          '/people/id/$personId/choices'
          '${kind.isEmpty ? '' : '?kind=${Uri.encodeQueryComponent(kind)}'}',
          const {},
        ),
      ),
    );
    if (q == null) throw ServerException(tx('app.server_call.unexpected'));
    notifyListeners();
    return q;
  }

  static String _newKey() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  @override
  Future<ChoiceOutcome> answer(Choice q, ChoiceAnswer a) async {
    final path = _answerPath(q.key.id);
    final key = _newKey();
    final said = switch (a) {
      PickOption() => ChoiceOutcome.picked,
      NoneOfThese() => ChoiceOutcome.none,
      PastedLink() => ChoiceOutcome.linked,
    };
    final queue = writes;
    // a link has to be read before anybody knows it leads to a person, so it is never queued
    if (queue == null || a is PastedLink) {
      try {
        await serverCall<Object?>(
          _controller,
          (c) => c.postJson(path, a.body, idempotencyKey: key),
        );
      } on ServerException catch (e) {
        if (e.status == 404) throw ServerException(tx('people.choice.gone'));
        // the server names a person's kinds of link, which a company's question does not take
        if (e.status == 400 && _refusesKind(e.detail)) {
          throw ServerException(
            linkKindWords(q.linkKinds),
            detail: e.detail,
            status: e.status,
            failure: e.failure,
          );
        }
        rethrow;
      }
      notifyListeners();
      return said;
    }
    try {
      final r = await queue.write(
        'POST',
        path,
        a.body,
        name: q.name,
        idempotencyKey: key,
        goneIsDone: true,
        local: () async {},
      );
      notifyListeners();
      return r.sent ? said : ChoiceOutcome.queued;
    } on ApiException catch (e) {
      if (e.status == 404) throw ServerException(tx('people.choice.gone'));
      throw ServerException(
        e.detail.isEmpty ? failureWords(e.failure) : serverWords(e.detail),
        detail: e.detail,
        status: e.status,
        failure: e.failure,
      );
    }
  }
}

/// Gives the screens below it the [PeopleChoices].
class PeopleChoicesScope extends InheritedWidget {
  const PeopleChoicesScope({
    super.key,
    required this.choices,
    this.openList,
    required super.child,
  });

  final PeopleChoices? choices;

  /// Opens Import and checks at the People tab.
  final void Function(BuildContext context)? openList;

  static PeopleChoices? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PeopleChoicesScope>()?.choices;

  static void Function(BuildContext context)? listOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PeopleChoicesScope>()
          ?.openList;

  @override
  bool updateShouldNotify(PeopleChoicesScope old) =>
      old.choices != choices || old.openList != openList;
}
