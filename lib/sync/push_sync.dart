import '../api/api_client.dart';
import '../app_controller.dart';
import '../harness/app_log.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../listen/portion/quote_audio.dart';
import '../lookup/check.dart' show splitSeries;
import '../lookup/isbn.dart' show isbnProblem;
import 'fingerprint.dart';
import 'paged_writes.dart';

/// What one push did.
class PushResult {
  const PushResult({
    this.worksSent = 0,
    this.quotesSent = 0,
    this.alreadyThere = 0,
    this.refused = const [],
    this.waiting = 0,
    this.stoppedBy,
    this.serverWorks,
  });

  /// Works and quotes the server had never seen, now created there and remembered here.
  final int worksSent;
  final int quotesSent;

  /// Quotes the server already held (a 409 with the row it clashed with): adopted, not duplicated.
  final int alreadyThere;

  /// Items the server refused with a reason (a 400). Each is named by what it is, never by what it says.
  final List<PushRefusal> refused;

  /// Quotes not tried because their work was refused or the push stopped before it.
  final int waiting;

  /// Set when the push stopped early: nobody to talk to, or the server said stop.
  final ApiFailure? stoppedBy;

  /// The server's `/books` and `/movies` lists as they stand after this push (what it read to find twins, with the
  /// works it made added), so the pull that follows in the same sync need not read them a second time. Null when
  /// the push did not read them (nothing new to send, or the lists could not be read).
  final Map<Realm, List<Map<String, Object?>>>? serverWorks;

  bool get complete => stoppedBy == null && refused.isEmpty && waiting == 0;
  int get sent => worksSent + quotesSent;
}

class PushRefusal {
  const PushRefusal(this.what, this.reason);

  /// "work 3", "quote 12": the phone's own id, so the line says which without quoting the reader's words.
  final String what;

  /// The server's reason (`{"error": ...}`), which is about the field, not the content.
  final String reason;
}

/// Sends the library to the paired server, once. What is already there (a `server_id`) is never sent again,
/// so running it twice sends nothing the second time, and a push that stopped half way carries on from
/// where it stopped.
///
/// PUSH ONLY. It never changes or deletes anything on the server, and never reads the server's library.
/// An edit made to an item after it was pushed does not go up either: that is a conflict question (which
/// side wins, per work and per quote, the owner's choice) that the pull step answers, not this one.
class PushSync {
  PushSync(this._store, this._controller, {this._log});

  final LibraryStore _store;
  final AppController _controller;
  final AppLog? _log;

  /// Whether a quote waits to be moved onto its work by the server (ADR-0165): sending it as a new one would make two.
  bool Function(int quoteId)? moving;

  Future<List<Quote>> _unsent() async => [
    for (final q in await _store.unsyncedQuotes())
      if (!(moving?.call(q.id) ?? false)) q,
  ];

  /// Told of each work this push created on the server, for what a new work's few fields do not carry.
  Future<void> Function(Work work, int serverId)? created;

  /// Whether the server lists `voice-source`, so a dictated quote can arrive as one. False for an older server and
  /// while the server has not been asked, and a dictated quote then goes up as `manual`, as it always did.
  bool get _serverTakesVoice =>
      _controller.check?.capabilities?.has('voice-source') ?? false;

  Future<PushResult>? _current;
  bool get running => _current != null;

  /// How much there is to send.
  Future<({int works, int quotes})> pending() async => (
    works: (await _store.unsyncedWorks()).length,
    quotes: (await _unsent()).length,
  );

  /// Whether a work waits to be sent: what decides, with the change feed, whether the phone first reads what the
  /// server has new ([PullSync.catchUp]) so that a work the web made since is linked rather than sent twice.
  Future<bool> hasUnsyncedWorks() async =>
      (await _store.unsyncedWorks()).isNotEmpty;

  /// Pushes everything not yet on the server. [onProgress] gets (done, total) after each item.
  ///
  /// With [serverTwins] (the default) the server's `/books` and `/movies` are read first when a work is to be sent, and a
  /// work the server already has is linked to it instead ([_withoutTwins]). The automatic sync passes false with a
  /// server that has the change feed: the feed's pages have just linked those twins ([PullSync.catchUp]), and reading
  /// every list to find them is what the feed is for not doing (ADR-0073).
  Future<PushResult> push({
    void Function(int done, int total)? onProgress,
    bool serverTwins = true,
  }) {
    // A second call while one is running joins it: the reader's tap and the automatic sync never run two at once.
    return _current ??= _push(
      onProgress,
      serverTwins,
    ).whenComplete(() => _current = null);
  }

  Future<PushResult> _push(
    void Function(int, int)? onProgress,
    bool serverTwins,
  ) async {
    if (!_controller.paired) {
      return const PushResult(stoppedBy: ApiFailure.unauthorised);
    }
    final unsynced = await _store.unsyncedWorks();
    final theirs = unsynced.isEmpty || !serverTwins
        ? null
        : await _serverWorks();
    final works = await _withoutTwins(unsynced, theirs);
    final quotes = await _unsent();
    // read once: the server id each work's quotes hang on, kept up to date as works go up below
    final byId = Map.of((await _store.worksIndex()).byId);
    final total = works.length + quotes.length;
    var done = 0;
    var worksSent = 0, quotesSent = 0, already = 0, handled = 0, waiting = 0;
    final refused = <PushRefusal>[];
    final refusedWorks = <int>{};
    ApiFailure? stopped;

    void tick() => onProgress?.call(++done, total);

    // A work first: its quotes need its id on the server.
    for (final w in works) {
      final path = _isScreen(w.kind) ? '/movies' : '/books';
      final body = _newWorkBody(w);
      var outcome = await _send(_controller, path, body);
      // another of the server's books may hold this ISBN: the work goes up without it rather than not at all
      if (outcome.id == null &&
          outcome.stopped == null &&
          body.remove('isbn') != null) {
        outcome = await _send(_controller, path, body);
      }
      if (outcome.stopped != null) {
        stopped = outcome.stopped;
        break;
      }
      if (outcome.id != null) {
        await _store.setWorkServerId(w.id, outcome.id!);
        await created?.call(w, outcome.id!);
        // What went up is what both sides now agree on. A server that answers without the month and day (an older one,
        // or one that already held this work with another) has not agreed on them: the next sync compares them.
        final key = monthDayKey(realmOfKind(w.kind));
        await _store.markWorkSynced(
          w.id,
          fingerprint(workFields(w, monthDay: outcome.row?[key] == w.monthDay)),
        );
        byId[w.id] = w.withServerId(outcome.id!);
        // the server's list now holds it too: the row it answered with, over what was sent
        theirs?[realmOfKind(w.kind)]!.add({
          ..._workBody(w),
          ...?outcome.row,
          'id': outcome.id!,
        });
        worksSent++;
      } else {
        refused.add(PushRefusal('work ${w.id}', outcome.reason));
        refusedWorks.add(w.id);
      }
      tick();
    }

    if (stopped == null) {
      for (final q in quotes) {
        final work = q.workId == null ? null : byId[q.workId];
        final serverWork = work?.serverId;
        if (q.workId != null && (work == null || serverWork == null)) {
          // Its work was refused (or is gone): there is nothing to hang the quote on.
          waiting++;
          handled++;
          tick();
          continue;
        }
        final outcome = await _send(
          _controller,
          _quotePath(work),
          _withAudio(
            _quoteBody(q, work, serverWork, voice: _serverTakesVoice),
            q,
            work,
          ),
        );
        if (outcome.stopped != null) {
          stopped = outcome.stopped;
          break;
        }
        handled++;
        if (outcome.id != null) {
          await _store.setQuoteServerId(q.id, outcome.id!);
          if (outcome.duplicate) {
            // The server's copy may read differently: no agreement is recorded, so the first pull compares.
            already++;
          } else {
            await _store.markQuoteSynced(
              q.id,
              fingerprint(quoteFields(q, realmOfQuote(work))),
            );
            quotesSent++;
          }
        } else {
          refused.add(PushRefusal('quote ${q.id}', outcome.reason));
        }
        tick();
      }
    }
    // A stop leaves the rest of the quotes untried: they go up the next time.
    if (stopped != null) waiting += quotes.length - handled;

    final result = PushResult(
      worksSent: worksSent,
      quotesSent: quotesSent,
      alreadyThere: already,
      refused: refused,
      waiting: waiting,
      stoppedBy: stopped,
      serverWorks: theirs,
    );
    _log?.info(
      'push: ${result.worksSent} works and ${result.quotesSent} quotes sent, '
      '${result.alreadyThere} already there, ${refused.length} refused, '
      '${result.waiting} waiting${stopped == null ? '' : ', stopped by $stopped'}',
    );
    for (final r in refused) {
      _log?.warn('push: ${r.what} refused: ${r.reason}');
    }
    return result;
  }

  /// The server's `/books` and `/movies` lists, read once a push; null when they cannot be read.
  Future<Map<Realm, List<Map<String, Object?>>>?> _serverWorks() async {
    try {
      return await _controller.withClient((c) async {
        Future<List<Map<String, Object?>>> list(String path, String key) async {
          final a = await c.getJson(path);
          final l = a is Map ? a[key] : null;
          return [
            if (l is List)
              for (final x in l)
                if (x is Map && x['id'] is int) Map<String, Object?>.from(x),
          ];
        }

        return {
          Realm.book: await list('/books', 'books'),
          Realm.screen: await list('/movies', 'movies'),
        };
      });
    } on ApiException {
      return null;
    }
  }

  /// Links a work that was never sent to the server's copy of it, when the server already has one with the
  /// same title (and creator), and leaves it out of what is sent: sending it would make a second copy. The first
  /// pull then compares the two and offers any difference as a conflict. If the server's lists could not be read
  /// ([theirs] null) the works are sent as they are, which stops at once if the server really is unreachable.
  ///
  /// The server's works are indexed once by realm and title ([WorkTwins]), so each work is a lookup, not a pass over
  /// the whole server: the same twins as comparing every pair, in a thousandth of the time at ten thousand works.
  Future<List<Work>> _withoutTwins(
    List<Work> works,
    Map<Realm, List<Map<String, Object?>>>? theirs,
  ) async {
    if (works.isEmpty || theirs == null) return works;
    final taken = <(Realm, int)>{
      for (final w in (await _store.worksIndex()).works)
        if (w.serverId != null) (realmOfKind(w.kind), w.serverId!),
    };
    final twins = WorkTwins<int>();
    for (final realm in [Realm.book, Realm.screen]) {
      for (final row in theirs[realm]!) {
        final id = row['id']! as int;
        if (taken.contains((realm, id))) continue;
        final sf = serverWorkFields(row, realm);
        twins.add(id, realm, sf['title']! as String, sf['creator']! as String);
      }
    }
    final left = <Work>[];
    final links = <(int, int)>[];
    for (final w in works) {
      final id = twins.claim(realmOfKind(w.kind), w.title, w.creator);
      if (id == null) {
        left.add(w);
      } else {
        links.add((w.id, id));
      }
    }
    // the links are written a page at a time, each page one write
    await pagedWrites(_store, links, (l) async {
      await _store.setWorkServerId(l.$1, l.$2);
      return null;
    });
    return left;
  }

  /// A book quote's audio time goes up with it when the server stores one (ADR-0057). A quote waiting to be sent
  /// keeps its audio on the phone while the server is away or too old, and the sync attaches it later.
  Map<String, Object?> _withAudio(
    Map<String, Object?> body,
    Quote q,
    Work? work,
  ) => work == null || _isScreen(work.kind)
      ? body
      : QuoteAudio.withAudio(body, q.audio, _controller.check?.capabilities);

  static String _quotePath(Work? w) => w == null
      ? '/quotes'
      : (_isScreen(w.kind) ? '/dialogues' : '/annotations');

  static bool _isScreen(WorkKind k) =>
      k == WorkKind.film || k == WorkKind.show || k == WorkKind.game;

  static Map<String, Object?> _workBody(Work w) => _isScreen(w.kind)
      ? {
          'title': w.title,
          'director': w.creator,
          'media_type': w.kind == WorkKind.film ? 'movie' : w.kind.name,
          if (w.year != null) 'release_year': w.year,
          if (w.year != null) 'release_circa': w.yearCirca,
          ..._date(w, 'release_md'),
        }
      : {
          'title': w.title,
          'author': w.creator,
          'language': w.language,
          if (w.year != null) 'published_year': w.year,
          if (w.year != null) 'published_circa': w.yearCirca,
          ..._date(w, 'published_md'),
        };

  /// A new work's month and day; and that the reader took them out, where they did before it ever went up.
  static Map<String, Object?> _date(Work w, String key) => {
    if (w.year != null && w.monthDay.isNotEmpty) key: w.monthDay,
    if (w.year != null && w.monthDay.isEmpty && w.monthDayMine) ...{
      key: '',
      'sources': {key: 'manual'},
    },
  };

  /// [_workBody] and what else the phone holds of a work going up for the first time: a lookup made with no server
  /// leaves a description, genres and the rest that the server has no other way to get (ADR-0156). Never a supplier's
  /// id, which would have the server fetch the record over what the reader has.
  static Map<String, Object?> _newWorkBody(Work w) {
    final d = w.details;
    final (series, at) = splitSeries(d.series);
    return {
      ..._workBody(w),
      if (d.description.isNotEmpty) 'description': d.description,
      if (d.genres.isNotEmpty) 'genres': d.genres,
      if (series.isNotEmpty) 'series': series,
      if (series.isNotEmpty && at > 0) 'series_index': at,
      if (d.publisher.isNotEmpty) 'publisher': d.publisher,
      if (!_isScreen(w.kind)) ...{
        if (d.subtitle.isNotEmpty) 'subtitle': d.subtitle,
        if (d.pages > 0) 'pages': d.pages,
        if (d.isbn.isNotEmpty && isbnProblem(d.isbn).isEmpty) 'isbn': d.isbn,
      },
    };
  }

  /// What a quote carries on every route, in the server's names. The server takes `manual`, `ocr` and, from the
  /// release that lists `voice-source`, `voice` as where a quote came from. The app's own word for the camera is
  /// `capture`, and the quote form has always stored `ocr` for a scanned page: both are `ocr`. Dictated text is
  /// `voice`, but only for a server that names the feature, because an older one answers 400 to a value it does not
  /// know and the quote would never go up.
  static String _sourceOf(Quote q, {required bool voice}) => switch (q.source) {
    'capture' || 'ocr' => 'ocr',
    'voice' => voice ? 'voice' : 'manual',
    _ => 'manual',
  };

  static Map<String, Object?> _common(Quote q, {required bool voice}) => {
    'quote': q.text,
    'note': q.note,
    'translation': q.translation,
    'language': q.language,
    'color': q.color,
    'favorite': q.favorite,
    'tags': q.tags,
    'source': _sourceOf(q, voice: voice),
    'noted_at': q.notedAt.toUtc().toIso8601String(),
  };

  static Map<String, Object?> _quoteBody(
    Quote q,
    Work? w,
    int? serverWork, {
    required bool voice,
  }) {
    if (w == null) {
      // A quote with no work: the server's standalone quote. The occasion is what the app calls its chapter,
      // and the place its location, the same pairing the Markdown export uses.
      return {
        ..._common(q, voice: voice),
        'speaker': q.speaker,
        'occasion': q.chapter,
        'place': q.location,
        ...q.kindFields.toServer(),
      };
    }
    if (_isScreen(w.kind)) {
      return {
        ..._common(q, voice: voice),
        'movie_id': serverWork,
        'character': q.speaker,
        'timestamp': q.location,
      };
    }
    return {
      ..._common(q, voice: voice),
      'book_id': serverWork,
      'character': q.speaker,
      'chapter': q.chapter,
      'location': q.location,
    };
  }

  /// One POST. A 201 gives the new id; a 409 gives the row that is already there; a 400 is this item's
  /// problem and the push carries on; anything that means "stop" (no network, the token refused, rate
  /// limited, forbidden, the server failing) ends the push and is reported.
  Future<_Outcome> _send(
    AppController c,
    String path,
    Map<String, Object?> body,
  ) async {
    try {
      final answer = await c.withClient(
        (client) => client.postJson(path, body),
      );
      if (answer == null) {
        return const _Outcome(stopped: ApiFailure.badResponse);
      }
      final id = answer is Map ? answer['id'] : null;
      if (id is! int) return const _Outcome(stopped: ApiFailure.badResponse);
      return _Outcome(id: id, row: Map<String, Object?>.from(answer as Map));
    } on ApiException catch (e) {
      if (e.status == 409) {
        final existing = e.body is Map ? (e.body as Map)['existing'] : null;
        final id = existing is Map ? existing['id'] : null;
        if (id is int) return _Outcome(id: id, duplicate: true);
        return _Outcome(reason: e.detail.isEmpty ? 'a duplicate' : e.detail);
      }
      if (e.status == 400) {
        return _Outcome(reason: e.detail.isEmpty ? 'refused' : e.detail);
      }
      return _Outcome(stopped: e.failure);
    }
  }
}

class _Outcome {
  const _Outcome({
    this.id,
    this.row,
    this.duplicate = false,
    this.reason = '',
    this.stopped,
  });
  final int? id;

  /// What the server answered a create with: the row it made.
  final Map<String, Object?>? row;
  final bool duplicate;
  final String reason;
  final ApiFailure? stopped;
}
