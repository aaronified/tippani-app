import 'package:flutter/foundation.dart' show listEquals;

import '../text/human_date.dart';
import '../text/partial_date.dart';
import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../app_controller.dart';
import '../harness/app_log.dart';
import '../library/library_store.dart';
import '../library/bulk_ops.dart' show WorkAsDraft;
import '../library/kind_fields.dart';
import '../library/models.dart';
import '../library/work_rating.dart';
import '../listen/portion/quote_audio.dart';
import '../listen/portion/quote_audio_waiting.dart';
import 'board_sync.dart';
import 'fingerprint.dart';
import 'paged_writes.dart';
import 'push_sync.dart' show PushRefusal;
import '../l10n/l10n.dart';

/// Whose version of a quote or work the reader keeps when both sides changed it.
enum ConflictSide { phone, server }

/// One field that reads differently on the phone and on the server.
class FieldDiff {
  const FieldDiff(this.label, this.phone, this.server);
  final String label;
  final String phone;
  final String server;
}

/// A work or quote changed on the phone AND on the server since they last agreed (or that the app cannot tell
/// the history of). Nothing is changed on either side until the reader chooses
/// ([ADR-0016](docs/wiki/ADR-0016-Conflicts-Are-Chosen-Per-Item-Never-By-A-Rule.md)). It is not stored: an
/// unresolved one is found again by the next sync.
class SyncConflict {
  const SyncConflict({
    required this.isWork,
    required this.localId,
    required this.realm,
    required this.serverId,
    required this.title,
    required this.diffs,
    required this.serverFields,
    required this.serverRow,
  });

  final bool isWork;
  final int localId;
  final Realm realm;
  final int serverId;

  /// A name for the screen to show (the work's title, the start of the quote). Never logged.
  final String title;
  final List<FieldDiff> diffs;
  final Fields serverFields;
  final Map<String, Object?> serverRow;
}

/// What one sync did.
class PullResult {
  const PullResult({
    this.worksAdded = 0,
    this.quotesAdded = 0,
    this.worksUpdated = 0,
    this.quotesUpdated = 0,
    this.worksSent = 0,
    this.quotesSent = 0,
    this.conflicts = const [],
    this.refused = const [],
    this.goneOnServer = 0,
    this.skipped = 0,
    this.deletedThere = 0,
    this.deletedHere = 0,
    this.relinked = 0,
    this.heldBack = 0,
    this.linked = 0,
    this.boards = 0,
    this.stoppedBy,
  });

  /// Boards and board filings that changed, either way.
  final int boards;

  /// Brought down: new on the server, or changed only there.
  final int worksAdded, quotesAdded, worksUpdated, quotesUpdated;

  /// Sent up: changed only on the phone.
  final int worksSent, quotesSent;
  final List<SyncConflict> conflicts;
  final List<PushRefusal> refused;

  /// Items a write found already gone from the server (it deleted them between the read and the write).
  final int goneOnServer;

  /// Deleted on the server because the reader deleted them here (they sit in the server's bin).
  final int deletedThere;

  /// Removed here because they were deleted on the server and had not been changed here since.
  final int deletedHere;

  /// Gone from the server but changed here since (or holding quotes that are only here): kept, and sent up
  /// again as new.
  final int relinked;

  /// Items the server no longer lists that were NOT removed here, because that is so many of them that the
  /// server itself looks wiped or restored from an old copy.
  final int heldBack;

  /// Unlinked phone works and quotes matched to the server's copy instead of being copied down a second time.
  final int linked;

  /// Server items that could not come down (a quote with no words, a quote whose work is not here).
  final int skipped;
  final ApiFailure? stoppedBy;

  int get brought =>
      worksAdded + quotesAdded + worksUpdated + quotesUpdated + boards;

  /// This result and [later]'s together, as one run (the feed read before a push, then the sync after it): counts
  /// added, the later's conflicts (it found them afresh) and its stop.
  PullResult and(PullResult later) => PullResult(
    worksAdded: worksAdded + later.worksAdded,
    quotesAdded: quotesAdded + later.quotesAdded,
    worksUpdated: worksUpdated + later.worksUpdated,
    quotesUpdated: quotesUpdated + later.quotesUpdated,
    worksSent: worksSent + later.worksSent,
    quotesSent: quotesSent + later.quotesSent,
    conflicts: [
      ...conflicts.where(
        (c) => !later.conflicts.any(
          (l) => l.isWork == c.isWork && l.localId == c.localId,
        ),
      ),
      ...later.conflicts,
    ],
    refused: [...refused, ...later.refused],
    goneOnServer: goneOnServer + later.goneOnServer,
    skipped: skipped + later.skipped,
    deletedThere: deletedThere + later.deletedThere,
    deletedHere: deletedHere + later.deletedHere,
    relinked: relinked + later.relinked,
    heldBack: heldBack + later.heldBack,
    linked: linked + later.linked,
    boards: boards + later.boards,
    stoppedBy: later.stoppedBy,
  );
  int get sent => worksSent + quotesSent;
}

enum _Verdict { same, pull, push, conflict }

/// Which side moved since they last agreed. [base] is the fingerprint stored then (null: never agreed).
_Verdict _decide(String? base, String phone, String server) {
  if (phone == server) return _Verdict.same;
  if (base == null) return _Verdict.conflict;
  if (phone == base) return _Verdict.pull;
  if (server == base) return _Verdict.push;
  return _Verdict.conflict;
}

/// [_decide] for a work. Two that never agreed and differ only in that one of them has a month and day are not at
/// odds: the one that has them fills the other, unless the phone's reader took them out ([cleared]).
_Verdict _decideWork(
  String? base,
  Fields phone,
  Fields server, {
  required bool cleared,
}) {
  final verdict = _decide(base, fingerprint(phone), fingerprint(server));
  if (base != null || verdict != _Verdict.conflict) return verdict;
  String rest(Fields f) => fingerprint({...f}..remove('month_day'));
  if (rest(phone) != rest(server)) return verdict;
  if (!phone.containsKey('month_day')) {
    return cleared ? _Verdict.push : _Verdict.pull;
  }
  return server.containsKey('month_day') ? verdict : _Verdict.push;
}

class _Fetched {
  _Fetched(this.works, this.quotes);
  final Map<Realm, List<Map<String, Object?>>> works;
  final Map<Realm, List<Map<String, Object?>>> quotes;
}

/// What one sync knows of the phone's library, read once at its start and kept up to date as it writes (ADR-0072).
class _Run {
  _Run(this.works, {required this.feed}) {
    for (final w in works.values) {
      if (w.serverId != null) {
        workBySid[(realmOfKind(w.kind), w.serverId!)] = w;
      } else {
        // the phone's works never sent, indexed once: a server work finds its twin by a lookup, not a pass over them all
        workTwins.add(w, realmOfKind(w.kind), w.title, w.creator);
      }
    }
  }

  /// Every work on the phone, by id.
  final Map<int, Work> works;

  /// Whether the rows come from the change feed, which can send one row twice in a run (a work again with each of its
  /// quotes, a row changed while the phone was paging): what is written is then read back, so the second time sees it.
  final bool feed;

  /// Whether the feed was read from the start (a first sync, or after the server said to start again).
  bool bootstrap = false;

  final workBySid = <(Realm, int), Work>{};
  final workTwins = WorkTwins<Work>();
  final quoteBySid = <(Realm, int), Quote>{};
  final quoteTwins = QuoteTwins<Quote>();

  /// Every quote on the phone that is linked to the server, and every one linked by this sync, for [PullSync._gone].
  final linked = <Quote>[];
  List<WaitingAudio>? waiting;

  /// The works and quotes a row of this sync was compared with, by their id here.
  final decidedWorks = <int>{}, decidedQuotes = <int>{};

  void putWork(Work w) {
    works[w.id] = w;
    if (w.serverId != null) workBySid[(realmOfKind(w.kind), w.serverId!)] = w;
  }

  void putQuote(Quote q) {
    final sid = q.serverId;
    if (sid == null) return;
    quoteBySid[(realmOfQuote(q.workId == null ? null : works[q.workId]), sid)] =
        q;
  }
}

/// One page of `GET /sync/changes`: the changed rows of each kind, what was deleted, and where to ask from next.
class _FeedPage {
  _FeedPage(
    this.books,
    this.movies,
    this.quotes,
    this.boards,
    this.deleted,
    this.next,
    this.more,
  );

  final List<Map<String, Object?>> books, movies, boards;

  /// Highlights, film lines and standalone quotes, each with its realm.
  final List<(Realm, Map<String, Object?>)> quotes;

  /// (kind, id): book, movie, annotation, dialogue, utterance, board.
  final List<(String, int)> deleted;
  final String next;
  final bool more;

  /// Reads a page, or null for anything that is not one: every one of the seven lists must be there, with `next` and
  /// `more`, so a page that lost a list is never read as "nothing changed".
  static _FeedPage? parse(Object? json) {
    if (json is! Map) return null;
    const keys = [
      'books',
      'movies',
      'annotations',
      'dialogues',
      'utterances',
      'boards',
      'deleted',
    ];
    if (keys.any((k) => json[k] is! List)) return null;
    final next = json['next'], more = json['more'];
    if (next is! String || next.isEmpty || more is! bool) return null;
    List<Map<String, Object?>> rows(String key) => [
      for (final x in json[key] as List)
        if (x is Map && x['id'] is int) Map<String, Object?>.from(x),
    ];
    return _FeedPage(
      rows('books'),
      rows('movies'),
      [
        for (final r in rows('annotations')) (Realm.book, r),
        for (final r in rows('dialogues')) (Realm.screen, r),
        for (final r in rows('utterances')) (Realm.loose, r),
      ],
      rows('boards'),
      [
        for (final d in json['deleted'] as List)
          if (d is Map && d['kind'] is String && d['id'] is int)
            (d['kind'] as String, d['id'] as int),
      ],
      next,
      more,
    );
  }
}

class _Put {
  const _Put({this.stopped, this.gone = false, this.reason});
  final ApiFailure? stopped;
  final bool gone;
  final String? reason;
  bool get ok => stopped == null && !gone && reason == null;
}

class _Tally {
  int worksAdded = 0, quotesAdded = 0, worksUpdated = 0, quotesUpdated = 0;
  int worksSent = 0, quotesSent = 0, gone = 0, skipped = 0;
  int deletedThere = 0, deletedHere = 0, relinked = 0, heldBack = 0, linked = 0;
  int boards = 0;
  final conflicts = <SyncConflict>[];
  final refused = <PushRefusal>[];
  ApiFailure? stopped;
}

/// The server's row for [q] with what the phone holds written over it, so a sticker or a chapter number the phone
/// never held survives the edit.
Map<String, Object?> quoteBody(
  Quote q,
  Realm realm,
  Map<String, Object?> row,
) => {
  ...row,
  'quote': q.text,
  'note': q.note,
  'translation': q.translation,
  'language': q.language,
  'color': q.color,
  'favorite': q.favorite,
  'tags': q.tags,
  'source': row['source'] ?? (q.source == 'capture' ? 'ocr' : 'manual'),
  ...switch (realm) {
    Realm.book => {
      'character': q.speaker,
      'chapter': q.chapter,
      'location': q.location,
    },
    Realm.screen => {'character': q.speaker, 'timestamp': q.location},
    Realm.loose => {
      'speaker': q.speaker,
      'occasion': q.chapter,
      'place': q.location,
      ...q.kindFields.toServer(),
    },
  },
};

DateTime? _serverTime(Object? v) {
  if (v is! String || v.trim().isEmpty) return null;
  var s = v.trim().replaceFirst(' ', 'T');
  if (!s.endsWith('Z') && !RegExp(r'[+-]\d\d:\d\d$').hasMatch(s)) s += 'Z';
  return DateTime.tryParse(s);
}

/// A local quote from the server's fields. [old], when given, keeps what the server does not hold: the
/// source, when it was noted, and a film quote's chapter.
QuoteDraft draftFromServer(Fields sf, Map row, int? workId, Quote? old) {
  final rawTags = row['tags'];
  return QuoteDraft(
    text: sf['text']! as String,
    workId: old?.workId ?? workId,
    translation: sf['translation']! as String,
    language: sf['language']! as String,
    speaker: sf['speaker']! as String,
    chapter: old != null && (sf['chapter']! as String).isEmpty
        ? old.chapter
        : sf['chapter']! as String,
    location: sf['location']! as String,
    note: sf['note']! as String,
    color: sf['color']! as String,
    favorite: sf['favorite']! as bool,
    notedAt:
        old?.notedAt ??
        _serverTime(row['noted_at']) ??
        _serverTime(row['created_at']),
    source: old?.source ?? 'import',
    // the server's audio time (only a book's annotation has one); none keeps what the phone holds
    audio: QuoteAudio.fromJson(row['audio']),
    // a standalone quote's kind and its kind's fields; a work's quote has none
    kindFields: (old?.workId ?? workId) == null
        ? KindFields.fromServer(row)
        : null,
    tags: [
      if (rawTags is List)
        for (final t in rawTags)
          if (t is String) t,
    ],
  );
}

/// Brings the server's library down and sends the phone's edits up, per work and per quote:
///
/// - only on the server: added here;
/// - changed only on the server: applied here;
/// - changed only on the phone: sent up (the server's own row, with the phone's fields written over it, so
///   what the phone does not hold is not wiped);
/// - changed on both, or never agreed and different: left alone and offered to the reader as a conflict.
///
/// WHO MOVED is read from a fingerprint of the fields that sync, stored at the last agreement
/// (`synced_hash`), not from timestamps: the server does not give a work's `updated_at` at all.
/// Deletes travel both ways ([ADR-0017](docs/wiki/ADR-0017-Deletes-Travel-Both-Ways-With-A-Wipe-Guard.md)).
class PullSync {
  PullSync(
    this._store,
    this._controller, {
    this._log,
    this._waiting,
    this._ratingWaiting,
  });

  final LibraryStore _store;
  final AppController _controller;
  final AppLog? _log;

  /// Bookmark quotes whose audio time is waiting for the reader to approve them (ADR-0057); null where there are none.
  final QuoteAudioWaiting? _waiting;

  /// Whether a change of the reader's to the ratings of the work with this server id has not reached the server yet. The
  /// server's own ratings are not taken for such a work, or the sync would undo the reader's change before it is sent
  /// (ADR-0075). Null where nothing waits.
  final bool Function(int serverId)? _ratingWaiting;

  /// Told the pictures the server gives the characters named on quotes (name to file), so a quote's chip can show a
  /// face before its work has been opened. Set by whoever keeps the people.
  void Function(Map<String, String> faces)? onFaces;

  /// The quotes the phone is moving onto a work and the server is not done moving (ADR-0165), by their id here and by
  /// the server's standalone row. Neither end is compared, linked or removed while that is so.
  bool Function(int quoteId)? moving;
  bool Function(int serverId)? movingRow;

  Future<PullResult>? _current;
  bool get running => _current != null;

  /// Runs a sync. A second call while one is running joins it rather than starting another, so the reader's tap
  /// and the automatic sync never run two at once.
  ///
  /// [works] is the server's `/books` and `/movies` lists as a push made just before this read them
  /// ([PushResult.serverWorks]): they are used instead of reading them again, unless a work deleted here goes to the
  /// server first, which the lists would still hold.
  ///
  /// With a server that offers the change feed ([incremental]) the lists are not read: the sync reads what changed
  /// since the last one ([ADR-0073](docs/wiki/ADR-0073-A-Sync-Reads-What-Changed-Since-The-Last-One.md)), and [works] is
  /// not needed.
  Future<PullResult> sync({Map<Realm, List<Map<String, Object?>>>? works}) =>
      _current ??= (incremental ? _changes() : _sync(works)).whenComplete(
        () => _current = null,
      );

  Future<_Fetched?> _fetch(Map<Realm, List<Map<String, Object?>>>? works) =>
      _controller.withClient((c) async {
        Future<List<Map<String, Object?>>> list(String path, String key) async {
          final a = await c.getJson(path);
          final l = a is Map ? a[key] : null;
          if (l is! List) {
            throw const ApiException(
              ApiFailure.badResponse,
              'not a list from the server',
            );
          }
          return [
            for (final x in l)
              if (x is Map && x['id'] is int) Map<String, Object?>.from(x),
          ];
        }

        return _Fetched(
          works ??
              {
                Realm.book: await list('/books', 'books'),
                Realm.screen: await list('/movies', 'movies'),
              },
          {
            Realm.book: await list('/annotations', 'annotations'),
            Realm.screen: await list('/dialogues', 'dialogues'),
            Realm.loose: await list('/quotes', 'utterances'),
          },
        );
      });

  Future<PullResult> _sync(
    Map<Realm, List<Map<String, Object?>>>? works,
  ) async {
    if (!_controller.paired) {
      return const PullResult(stoppedBy: ApiFailure.unauthorised);
    }
    final t = _Tally();
    // What the reader deleted goes first, so the lists read next cannot bring it back.
    final deletions = await _store.pendingDeletions();
    // lists read before a work's delete went up would bring it back down: read again
    if (deletions.any((d) => d.route == '/books' || d.route == '/movies')) {
      works = null;
    }
    await _sendDeletions(deletions, t);
    if (t.stopped != null) return _finish(t);
    // Everything else is read before anything is changed, so a connection that fails half way changes nothing.
    final _Fetched? got;
    try {
      got = await _fetch(works);
    } on ApiException catch (e) {
      t.stopped = e.failure;
      return _finish(t);
    }
    if (got == null) {
      t.stopped = ApiFailure.unauthorised;
      return _finish(t);
    }
    _passFaces([for (final rows in got.quotes.values) ...rows]);
    // The library is read once a sync: the works here (kept up to date as the sync writes them), the quotes at the
    // start of their step. Every write goes a page at a time, each page one write that is not the reader's edit.
    final run = _Run(Map.of((await _store.worksIndex()).byId), feed: false);
    await _worksStep(
      [
        for (final realm in [Realm.book, Realm.screen])
          for (final row in got.works[realm]!) (realm, row),
      ],
      t,
      run,
    );
    if (t.stopped == null) {
      await _readQuotes(run);
      await _quotesStep(
        [
          for (final realm in Realm.values)
            for (final row in got.quotes[realm]!) (realm, row),
        ],
        t,
        run,
      );
    }
    if (t.stopped == null) await _syncBoards(got, t);
    if (t.stopped == null) {
      await _gone(
        {
          for (final r in [Realm.book, Realm.screen])
            r: {for (final w in got.works[r]!) w['id']! as int},
        },
        {
          for (final r in Realm.values)
            r: {for (final q in got.quotes[r]!) q['id']! as int},
        },
        t,
        run,
      );
    }
    return _finish(t);
  }

  // ---- the change feed (ADR-0073) ---------------------------------------------------------------------------

  /// Whether this sync reads the server's change feed instead of every list: the server offers the feed this app
  /// speaks, and the phone is paired (the place in the feed is kept per server and account).
  bool get incremental =>
      serverHasIncrementalSync(_controller.check?.capabilities) &&
      _controller.owner != null;

  /// Brings the phone up to date with the change feed and does nothing else: what the reader deleted goes up, then
  /// the pages are read and written. The automatic sync runs this before a push that has new works to send, so a work
  /// the web made since the last sync is linked to the phone's copy of it rather than sent a second time (a full sync
  /// read every list for that). Joins a sync already running.
  Future<PullResult> catchUp() =>
      _current ??= _changes(sendLocal: false)
          .whenComplete(() => _current = null);

  Future<PullResult> _changes({bool sendLocal = true}) async {
    final owner = _controller.owner;
    if (!_controller.paired || owner == null) {
      return const PullResult(stoppedBy: ApiFailure.unauthorised);
    }
    final t = _Tally();
    // What the reader deleted goes first, so the pages read next cannot bring it back; and a deleted board's quotes are
    // moved on the server before the pages say where they are.
    await _sendDeletions(await _store.pendingDeletions(), t);
    if (t.stopped != null) return _finish(t);
    final boards = BoardSync(_store, _controller, log: _log);
    _addBoards(t, await boards.sendDeletions());
    if (t.stopped != null) return _finish(t);
    final run = await _feed(t, owner, boards);
    if (run == null || t.stopped != null || !sendLocal) return _finish(t);
    // What changed here and that no page brought the server's row for: sent, or offered as a conflict. After a read of
    // the whole library there is none (every linked row came, and one that did not is gone).
    if (!run.bootstrap) await _localEdits(t, run);
    if (t.stopped == null) _addBoards(t, await boards.sendLocal());
    if (t.stopped == null) {
      _addBoards(t, await boards.filing(const [], unchangedWhenAbsent: true));
    }
    return _finish(t);
  }

  void _addBoards(_Tally t, BoardResult b, [String what = 'a board']) {
    t.boards += b.changed;
    for (final r in b.refused) {
      t.refused.add(PushRefusal(what, r));
    }
    if (b.stoppedBy != null) t.stopped = b.stoppedBy;
  }

  /// Reads the feed from the kept place, a page at a time, writing each page before the next is asked for; the place
  /// is kept after each page is written, so a sync that stops keeps every page before it and a crash reads one page
  /// again (every row is written as an upsert, so twice is the same as once).
  ///
  /// With no place kept (the first sync with this server and account, or after the server said to start again) the feed
  /// is the whole library, and the place is kept only once the last page is written: what the phone holds that no page
  /// named is then gone from the server, and is removed as after a full read, with the same guard against a server that
  /// looks wiped. A read of the whole library that stops is read again from the start next time, never continued, so
  /// that step is never skipped.
  ///
  /// Returns null when it stopped ([t] says why).
  Future<_Run?> _feed(_Tally t, String owner, BoardSync boards) async {
    String? since = await _store.syncCursor(owner);
    var bootstrap = since == null;
    final run = _Run(Map.of((await _store.worksIndex()).byId), feed: true);
    await _readQuotes(run);
    final seenWorks = {Realm.book: <int>{}, Realm.screen: <int>{}};
    final seenQuotes = {for (final r in Realm.values) r: <int>{}};
    final seenBoards = <int>{};
    var pages = 0;
    while (true) {
      final Object? got;
      try {
        final at = since;
        got = await _controller.withClient<Object?>(
          (c) => c.getJson(
            at == null
                ? '/sync/changes?limit=$syncPage'
                : '/sync/changes?since=${Uri.encodeQueryComponent(at)}&limit=$syncPage',
          ),
        );
      } on ApiException catch (e) {
        t.stopped = e.failure;
        return null;
      }
      if (got == null) {
        t.stopped = ApiFailure.unauthorised;
        return null;
      }
      if (got is Map && got['reset'] == true) {
        // A place the server no longer honours (its library was restored, or the place is older than the deletions it
        // keeps): forgotten, and the whole library read once. A read from the start is never told to start again.
        if (bootstrap) {
          t.stopped = ApiFailure.badResponse;
          return null;
        }
        _log?.info(
          'sync: the server asked for the whole library to be read again',
        );
        await _store.forgetSyncCursor();
        since = null;
        bootstrap = true;
        continue;
      }
      final page = _FeedPage.parse(got);
      if (page == null) {
        t.stopped = ApiFailure.badResponse;
        return null;
      }
      pages++;
      await _page(page, t, run, boards);
      if (t.stopped != null) return null;
      if (bootstrap) {
        for (final r in page.books) {
          seenWorks[Realm.book]!.add(r['id']! as int);
        }
        for (final r in page.movies) {
          seenWorks[Realm.screen]!.add(r['id']! as int);
        }
        for (final (realm, r) in page.quotes) {
          seenQuotes[realm]!.add(r['id']! as int);
        }
        for (final r in page.boards) {
          seenBoards.add(r['id']! as int);
        }
      }
      since = page.next;
      if (!bootstrap) await _store.setSyncCursor(owner, page.next);
      if (!page.more) break;
      // a breath between pages, so a frame can be drawn
      await Future<void>.delayed(Duration.zero);
    }
    if (bootstrap) {
      final heldBefore = t.heldBack;
      await _gone(seenWorks, seenQuotes, t, run);
      final missing = await boards.missing(seenBoards);
      t.boards += missing.removed;
      if (t.heldBack > heldBefore || missing.heldBack > 0) {
        // The server looked wiped, so what it no longer has was kept here. No place is kept either: a place would make
        // the next sync read only what changed after it, and the rows held back would never be looked at again. The
        // next sync reads the whole library again and decides afresh.
        _log?.info(
          'sync: the server looked wiped; nothing removed, and the whole library is read again next time',
        );
      } else {
        await _store.setSyncCursor(owner, since);
      }
    }
    run.bootstrap = bootstrap;
    _log?.info(
      'sync: read $pages page${pages == 1 ? '' : 's'} of the change feed${bootstrap ? ', the whole library' : ''}',
    );
    return run;
  }

  /// Writes one page of the feed: its works, then its boards, then its quotes (a quote's work and board came on the same
  /// page), then what it says was deleted, then where its standalone quotes are filed.
  Future<void> _page(
    _FeedPage page,
    _Tally t,
    _Run run,
    BoardSync boards,
  ) async {
    _passFaces([for (final (_, r) in page.quotes) r]);
    await _worksStep(
      [
        for (final r in page.books) (Realm.book, r),
        for (final r in page.movies) (Realm.screen, r),
      ],
      t,
      run,
    );
    if (t.stopped != null) return;
    final goneBoards = [
      for (final (kind, id) in page.deleted)
        if (kind == 'board') id,
    ];
    if (page.boards.isNotEmpty || goneBoards.isNotEmpty) {
      _addBoards(
        t,
        await _store.bulk(() => boards.applyPage(page.boards, goneBoards)),
      );
    }
    await _quotesStep(page.quotes, t, run);
    if (t.stopped != null) return;
    await _deleted(page.deleted, t, run);
    final loose = [
      for (final (realm, r) in page.quotes)
        if (realm == Realm.loose) r,
    ];
    if (loose.isNotEmpty) {
      _addBoards(t, await boards.filing(loose), 'a quote\'s board');
    }
  }

  /// What a page says the server deleted. A quote goes here if it was not changed here since they last agreed, and is
  /// otherwise kept and sent again as new; a work goes when nothing is left under it. The server takes a work's quotes
  /// with it, so a deleted work's quotes are settled with it, whichever page their own deletions come on. Ids the phone
  /// never held are passed over. No wipe guard: these are deletions the server named, not rows that went missing.
  Future<void> _deleted(List<(String, int)> gone, _Tally t, _Run run) async {
    if (gone.isEmpty) return;
    await _store.bulk(() async {
      for (final (kind, id) in gone) {
        final realm = switch (kind) {
          'annotation' => Realm.book,
          'dialogue' => Realm.screen,
          'utterance' => Realm.loose,
          _ => null,
        };
        if (realm == null) continue;
        final held = run.quoteBySid.remove((realm, id));
        if (held != null) await _goneQuote(held.id, realm, t);
      }
      Map<int, List<(Realm, int)>>? under;
      for (final (kind, id) in gone) {
        final realm = switch (kind) {
          'book' => Realm.book,
          'movie' => Realm.screen,
          _ => null,
        };
        if (realm == null) continue;
        final held = run.workBySid.remove((realm, id));
        if (held == null) continue;
        under ??= () {
          final by = <int, List<(Realm, int)>>{};
          for (final e in run.quoteBySid.entries) {
            final w = e.value.workId;
            if (w != null) by.putIfAbsent(w, () => []).add(e.key);
          }
          return by;
        }();
        for (final key in under[held.id] ?? const <(Realm, int)>[]) {
          final q = run.quoteBySid.remove(key);
          if (q != null) await _goneQuote(q.id, key.$1, t);
        }
        final w = await _store.work(held.id);
        if (w == null) continue;
        if (await _store.countQuotes(workId: w.id) == 0 && _unchanged(w)) {
          await _store.dropWork(w.id);
          run.works.remove(w.id);
          t.deletedHere++;
        } else {
          await _store.unlinkWork(w.id);
          run.works[w.id] = w.withServerId(null);
          t.relinked++;
        }
      }
    });
  }

  /// Whether [w] is as it was when the phone and the server last agreed, with or without a month and day (an older
  /// server holds none, so theirs was agreed without).
  static bool _unchanged(Work w) =>
      w.syncedHash != null &&
      (w.syncedHash == fingerprint(workFields(w)) ||
          w.syncedHash == fingerprint(workFields(w, monthDay: false)));

  /// A quote the server no longer has: removed here when unchanged since they agreed, else kept and unlinked (sent
  /// up again as new). Read afresh, so an edit made while the sync ran is not lost.
  Future<void> _goneQuote(int id, Realm realm, _Tally t) async {
    final q = await _store.quote(id);
    if (q == null) return;
    if (q.syncedHash != null &&
        q.syncedHash == fingerprint(quoteFields(q, realm))) {
      await _store.dropQuote(q.id);
      t.deletedHere++;
    } else {
      await _store.unlinkQuote(q.id);
      t.relinked++;
    }
  }

  /// The works and quotes changed here since they last agreed with the server (or never agreed), that no page of this
  /// sync brought: the server has not changed them since the last sync, so the feed will not send them, and each is
  /// compared with the server's row read for it ([_serverRows]; a full read compared them with the lists). One that is
  /// gone there is kept and sent as new. A book quote whose audio time the server is not known to hold is read the same
  /// way, so the time goes up although nothing else changed (the full read sent it from the list).
  Future<void> _localEdits(_Tally t, _Run run) async {
    for (final realm in [Realm.book, Realm.screen]) {
      final works = [
        for (final w in run.works.values)
          if (w.serverId != null &&
              realmOfKind(w.kind) == realm &&
              !run.decidedWorks.contains(w.id) &&
              w.syncedHash != fingerprint(workFields(w)))
            w,
      ];
      if (works.isEmpty) continue;
      final rows = await _serverRows(
        workRoute(realm),
        realm == Realm.book ? 'books' : 'movies',
        [for (final w in works) w.serverId!],
        listed: run.workBySid.keys.where((k) => k.$1 == realm).length,
        t: t,
        one: (id) async {
          try {
            final got = await _get('${workRoute(realm)}/$id');
            if (got is! Map || got['id'] != id) {
              throw const ApiException(ApiFailure.badResponse);
            }
            return Map<String, Object?>.from(got);
          } on ApiException catch (e) {
            if (e.status == 404) return null;
            rethrow;
          }
        },
      );
      if (rows == null) return;
      for (final w in works) {
        final row = rows[w.serverId!];
        if (row == null) {
          // gone there, and changed here: kept, and sent as new
          await _store.bulk(() => _store.unlinkWork(w.id));
          run.putWork(w.withServerId(null));
          t.relinked++;
          continue;
        }
        if (!await _settleWork(w, realm, row, t, run)) return;
      }
    }
    final audioUnsent = serverHasQuoteAudio(_controller.check?.capabilities)
        ? await _store.quotesAudioNotOnServer()
        : const <int>{};
    for (final realm in Realm.values) {
      final quotes = [
        for (final MapEntry(key: (r, _), value: q) in run.quoteBySid.entries)
          if (r == realm &&
              !run.decidedQuotes.contains(q.id) &&
              (q.syncedHash != fingerprint(quoteFields(q, realm)) ||
                  (realm == Realm.book && audioUnsent.contains(q.id))))
            q,
      ];
      if (quotes.isEmpty) continue;
      final key = _listKey(realm);
      final rows = await _serverRows(
        quoteRoute(realm),
        key,
        [for (final q in quotes) q.serverId!],
        listed: run.quoteBySid.keys.where((k) => k.$1 == realm).length,
        t: t,
        // there is no GET of one quote on every route; the list's `?id=` is the one-row read
        one: (id) async {
          final got = await _get('${quoteRoute(realm)}?id=$id');
          final l = got is Map ? got[key] : null;
          if (l is! List) throw const ApiException(ApiFailure.badResponse);
          // a server older than the filter answers the whole list: the row is picked out of it all the same
          final row = l
              .whereType<Map>()
              .where((r) => r['id'] == id)
              .firstOrNull;
          return row == null ? null : Map<String, Object?>.from(row);
        },
      );
      if (rows == null) return;
      for (final q in quotes) {
        final row = rows[q.serverId!];
        if (row == null) {
          await _store.bulk(() => _goneQuote(q.id, realm, t));
          continue;
        }
        await _quotesStep([(realm, row)], t, run);
        if (t.stopped != null) return;
      }
    }
  }

  /// Rows asked for by one call each, at most: past this many, the list is read instead when that takes fewer calls.
  static const _oneByOne = 8;

  /// The server's rows for [ids] on the list at [route] (whose rows are under [key]), by id; null for one that is gone.
  /// Null altogether when the sync must stop ([t] says why).
  ///
  /// Each is read on its own ([one]) unless there are more than [_oneByOne] of them and reading the list a page at a
  /// time takes under a third as many calls ([listed] is about how many rows the list holds: what the phone has linked
  /// of it). The list's rows are the shape `?id=` answers with, so the result is the same either way. A row the pages
  /// did not carry is read on its own before it is called gone: the list is in newest-first order, and a row deleted on
  /// the web while the phone paged moves every later row up a place, so absence from the pages proves nothing.
  Future<Map<int, Map<String, Object?>?>?> _serverRows(
    String route,
    String key,
    List<int> ids, {
    required int listed,
    required _Tally t,
    required Future<Map<String, Object?>?> Function(int id) one,
  }) async {
    final found = <int, Map<String, Object?>?>{};
    final want = ids.toSet();
    try {
      final pages = (listed / listPage).ceil().clamp(1, 1 << 20);
      if (want.length > _oneByOne && want.length > 3 * pages) {
        for (var offset = 0; ; offset += listPage) {
          final got = await _get('$route?limit=$listPage&offset=$offset');
          final l = got is Map ? got[key] : null;
          if (l is! List) throw const ApiException(ApiFailure.badResponse);
          for (final r in l) {
            if (r is Map && want.contains(r['id'])) {
              found[r['id']! as int] = Map<String, Object?>.from(r);
            }
          }
          if (l.length < listPage || found.length == want.length) break;
        }
      }
      for (final id in want) {
        if (!found.containsKey(id)) found[id] = await one(id);
      }
    } on ApiException catch (e) {
      t.stopped = e.failure;
      return null;
    }
    return found;
  }

  /// The size of a page of a list read by [_serverRows]: the most the server gives at once.
  static const listPage = 1000;

  /// One read, or an [ApiException] (unauthorised when the phone is no longer paired).
  Future<Object?> _get(String path) async {
    var answered = false;
    final got = await _controller.withClient<Object?>((c) async {
      final a = await c.getJson(path);
      answered = true;
      return a;
    });
    if (!answered) throw const ApiException(ApiFailure.unauthorised);
    return got;
  }

  static String _listKey(Realm r) => switch (r) {
    Realm.book => 'annotations',
    Realm.screen => 'dialogues',
    Realm.loose => 'utterances',
  };

  /// Compares one work changed here with the server's row for it, read on its own ([_localEdits]): sent, marked
  /// agreed, or offered as a conflict. Only the fields that sync are read from the row (it is the work's own record,
  /// not a list's row, so the shelf and the cover are left to the feed). False when the sync must stop.
  Future<bool> _settleWork(
    Work w,
    Realm realm,
    Map<String, Object?> row,
    _Tally t,
    _Run run,
  ) async {
    final sf = serverWorkFields(row, realm);
    final sfp = fingerprint(sf);
    final held = row.containsKey(monthDayKey(realm));
    final lf = workFields(w, monthDay: held);
    final lfp = fingerprint(lf);
    switch (_decideWork(w.syncedHash, lf, sf, cleared: w.monthDayMine)) {
      case _Verdict.same:
        await _store.bulk(() => _store.markWorkSynced(w.id, lfp));
        run.putWork(w.withSyncedHash(lfp));
      case _Verdict.pull:
        run.putWork(await _applyWork(w, sf, sfp, held: held));
        t.worksUpdated++;
      case _Verdict.push:
        final (p, agreed) = await _putWork(w, realm, w.serverId!);
        if (p.ok) {
          await _store.bulk(() => _store.markWorkSynced(w.id, agreed));
          await _reread(run, w.id);
          t.worksSent++;
          return true;
        }
        return _note(t, 'work ${w.id}', p);
      case _Verdict.conflict:
        t.conflicts.add(
          SyncConflict(
            isWork: true,
            localId: w.id,
            realm: realm,
            serverId: w.serverId!,
            title: w.title,
            diffs: _diffs(lf, sf),
            serverFields: sf,
            serverRow: row,
          ),
        );
    }
    return true;
  }

  /// Every quote on the phone, read once a sync into [run]: those on the server by their id there, the rest indexed for
  /// their twins.
  Future<void> _readQuotes(_Run run) async {
    for (final q in await _store.quotes()) {
      if (moving?.call(q.id) ?? false) continue;
      if (q.serverId != null) {
        run.putQuote(q);
        run.linked.add(q);
      } else {
        run.quoteTwins.add(q, q.workId, q.text);
      }
    }
    run.waiting = _waiting?.load();
  }

  void _passFaces(List<Map<String, Object?>> quoteRows) {
    final sink = onFaces;
    if (sink == null) return;
    final faces = <String, String>{};
    {
      for (final r in quoteRows) {
        final imgs = r['character_images'];
        if (imgs is! List) continue;
        for (final i in imgs) {
          if (i is! Map) continue;
          final name = '${i['name'] ?? ''}'.trim();
          final path = '${i['path'] ?? ''}'.trim();
          if (name.isNotEmpty && path.isNotEmpty) faces[name] = path;
        }
      }
    }
    if (faces.isNotEmpty) sink(faces);
  }

  PullResult _finish(_Tally t) {
    final result = PullResult(
      worksAdded: t.worksAdded,
      quotesAdded: t.quotesAdded,
      worksUpdated: t.worksUpdated,
      quotesUpdated: t.quotesUpdated,
      worksSent: t.worksSent,
      quotesSent: t.quotesSent,
      conflicts: t.conflicts,
      refused: t.refused,
      goneOnServer: t.gone,
      skipped: t.skipped,
      deletedThere: t.deletedThere,
      deletedHere: t.deletedHere,
      relinked: t.relinked,
      heldBack: t.heldBack,
      linked: t.linked,
      boards: t.boards,
      stoppedBy: t.stopped,
    );
    _log?.info(
      'sync: brought down ${result.worksAdded} new and ${result.worksUpdated} changed works, '
      '${result.quotesAdded} new and ${result.quotesUpdated} changed quotes; sent '
      '${result.worksSent} works and ${result.quotesSent} quotes; ${t.conflicts.length} conflicts, '
      '${t.refused.length} refused, ${t.gone} gone on the server, ${t.skipped} skipped, '
      '${t.deletedThere} deleted there, ${t.deletedHere} deleted here, ${t.relinked} relinked, '
      '${t.heldBack} held back, ${t.linked} linked to a twin'
      '${t.stopped == null ? '' : ', stopped by ${t.stopped}'}',
    );
    for (final r in t.refused) {
      _log?.warn('sync: ${r.what} refused: ${r.reason}');
    }
    return result;
  }

  // ---- boards -------------------------------------------------------------------------------------

  Future<void> _syncBoards(_Fetched got, _Tally t) async {
    final sync = BoardSync(_store, _controller, log: _log);
    final b = await sync.boards();
    t.boards += b.changed;
    for (final r in b.refused) {
      t.refused.add(PushRefusal('a board', r));
    }
    if (b.stoppedBy != null) {
      t.stopped = b.stoppedBy;
      return;
    }
    final f = await sync.filing(
      got.quotes[Realm.loose]!,
      stale: b.removedThere > 0,
    );
    t.boards += f.changed;
    for (final r in f.refused) {
      t.refused.add(PushRefusal('a quote\'s board', r));
    }
    if (f.stoppedBy != null) t.stopped = f.stoppedBy;
  }

  // ---- works --------------------------------------------------------------------------------------

  /// Brings [rows] (the server's work rows, with their realm) into the phone's library; [run] is the library as this
  /// sync knows it, and what this step writes is written into it too.
  Future<void> _worksStep(
    List<(Realm, Map<String, Object?>)> rows,
    _Tally t,
    _Run run,
  ) async {
    await pagedWrites(_store, rows, (e) async {
      final (realm, row) = e;
      final id = row['id']! as int;
      final sf = serverWorkFields(row, realm);
      final sfp = fingerprint(sf);
      var w = run.workBySid[(realm, id)];
      if (w == null) {
        // A phone work never sent, that the server already has: the same work, not a second one.
        final twin = run.workTwins.claim(
          realm,
          sf['title']! as String,
          sf['creator']! as String,
        );
        if (twin != null) {
          await _store.setWorkServerId(twin.id, id);
          w = twin.withServerId(id);
          run.putWork(w);
          t.linked++;
        }
      }
      final cover = _coverOf(row, realm);
      if (w == null) {
        final adopted = await _store.adoptWork(_workDraft(sf, null), id, sfp);
        run.putWork(adopted);
        if (cover.isNotEmpty) await _store.setWorkCover(adopted.id, cover);
        await _keepShelf(adopted, row);
        run.decidedWorks.add(adopted.id);
        if (run.feed) await _reread(run, adopted.id);
        t.worksAdded++;
        return null;
      }
      run.decidedWorks.add(w.id);
      // A cover the phone holds and the server has none for (one fetched from Audiobookshelf, say) is kept: the
      // server's "no cover" is not a removal, and taking it would blank the picture a moment after it arrived.
      // A cover the reader removes through the app is cleared on the phone by that very action.
      if (w.cover != cover && !(cover.isEmpty && w.cover.isNotEmpty)) {
        await _store.setWorkCover(w.id, cover);
      }
      await _keepShelf(w, row);
      // an older server says nothing of a month and day: they are the phone's, and no difference
      final held = row.containsKey(monthDayKey(realm));
      final lf = workFields(w, monthDay: held);
      final lfp = fingerprint(lf);
      switch (_decideWork(w.syncedHash, lf, sf, cleared: w.monthDayMine)) {
        case _Verdict.same:
          if (w.syncedHash != lfp) await _store.markWorkSynced(w.id, lfp);
        case _Verdict.pull:
          run.putWork(await _applyWork(w, sf, sfp, held: held));
          t.worksUpdated++;
        case _Verdict.push:
          final phone = w;
          if (run.feed) await _reread(run, phone.id);
          return () async {
            final (p, agreed) = await _putWork(phone, realm, id);
            if (p.ok) {
              await _store.markWorkSynced(phone.id, agreed);
              if (run.feed) await _reread(run, phone.id);
              t.worksSent++;
              return true;
            }
            return _note(t, 'work ${phone.id}', p);
          };
        case _Verdict.conflict:
          t.conflicts.add(
            SyncConflict(
              isWork: true,
              localId: w.id,
              realm: realm,
              serverId: id,
              title: w.title,
              diffs: _diffs(lf, sf),
              serverFields: sf,
              serverRow: row,
            ),
          );
      }
      if (run.feed) await _reread(run, w.id);
      return null;
    });
  }

  /// Reads work [id] back into [run] after this sync wrote it: the feed can send the same work again in this run (with
  /// each quote of it), and the second time must see what the first wrote.
  Future<void> _reread(_Run run, int id) async {
    final now = await _store.work(id);
    if (now != null) run.putWork(now);
  }

  /// Where in the audiobook a book quote was said (ADR-0057), kept apart from the fingerprint so quotes made before it
  /// existed do not look changed. The server's value is taken when the phone has none; a bookmark quote that is
  /// waiting in Pending imports gets its value when the approved quote arrives; and a value only the phone has is sent up
  /// by itself, with the server's own row otherwise as it is, so it can never carry a text change along. Whether the
  /// server holds a time is kept with the quote, from its row, so the change feed (which sends no row the server did
  /// not change) still finds a time to send. Returns false when the sync must stop.
  Future<bool> _audioStep(
    Quote q,
    Realm realm,
    Map row,
    Work? work,
    List<WaitingAudio>? waiting,
    _Tally t, {
    bool send = true,
  }) async {
    final later = await _audioHere(q, realm, row, work, waiting, t, send: send);
    return later == null || await later();
  }

  /// [_audioStep]'s writes on the phone, made now; the send to the server, when one is due, handed back to be made
  /// once the page is written.
  Future<Later?> _audioHere(
    Quote q,
    Realm realm,
    Map row,
    Work? work,
    List<WaitingAudio>? waiting,
    _Tally t, {
    bool send = true,
  }) async {
    if (realm != Realm.book) return null;
    final theirs = QuoteAudio.fromJson(row['audio']);
    var mine = q.audio;
    if (mine == null && theirs != null) {
      await _store.setQuoteAudio(q.id, theirs);
      await _store.setQuoteAudioOnServer(q.id, true);
      return null;
    }
    if (mine == null && waiting != null && work != null) {
      final hit = waiting
          .where((w) => w.isFor(work.title, work.creator, q.text))
          .firstOrNull;
      if (hit != null) {
        mine = hit.audio;
        await _store.setQuoteAudio(q.id, mine);
        waiting.remove(hit);
        await _waiting?.remove(hit);
      }
    }
    if (mine == null) return null;
    final speaks = serverHasQuoteAudio(_controller.check?.capabilities);
    // what the server holds is what its row says; a time sent here is marked when the next sync reads the row back
    await _store.setQuoteAudioOnServer(q.id, theirs != null);
    if (!send || theirs != null || !speaks) return null;
    final audio = mine;
    return () async {
      final p = await _write(
        (c) => c.putJson('${quoteRoute(realm)}/${row['id']}', {
          ...row,
          'audio': audio.toJson(),
        }),
      );
      // nothing is marked on success: the write puts the row in the change log, and the next sync reads it back with the
      // time in it and marks it then (and if the time did not stick, sends it again)
      return p.ok || _note(t, 'quote ${q.id}', p);
    };
  }

  /// Keeps the shelf status and progress, the genres, the ratings and the file types the server holds for a work
  /// (read-only here), so the library can show, group and filter by them without opening each work. The reader's own
  /// ratings are the server's too, except for a work whose change of them is still waiting to be sent. Changes nothing
  /// that syncs.
  Future<void> _keepShelf(Work w, Map row) async {
    final status = row['status'] is String ? (row['status'] as String) : '';
    final progress = row['progress'] is int
        ? (row['progress'] as int).clamp(0, 100)
        : 0;
    final audioStatus = row['audio_status'] is String
        ? (row['audio_status'] as String)
        : '';
    final audioProgress = row['audio_progress'] is int
        ? (row['audio_progress'] as int).clamp(0, 100)
        : 0;
    final g = row['genres'];
    final genres = [
      if (g is List)
        for (final x in g)
          if (x is String && x.trim().isNotEmpty) x.trim(),
    ];
    final sameGenres =
        genres.length == w.details.genres.length &&
        [
          for (var i = 0; i < genres.length; i++)
            genres[i] == w.details.genres[i],
        ].every((b) => b);
    final shelf = ServerShelf.read(row);
    final sid = w.serverId;
    final waiting = sid != null && (_ratingWaiting?.call(sid) ?? false);
    final taken = w.details.withShelf(shelf, takeOwn: !waiting);
    // The series and the ISBN a book row carries (ADR-0085): the series, with its place, is what stacks the library, and
    // it used to come only when the work's page was opened. What the server leaves empty is not taken, so a series the
    // phone holds is never blanked by a row that has none; the ISBN only fills a blank.
    final rowSeries = joinSeries(
      row['series'] is String ? (row['series'] as String) : '',
      row['series_index'],
    );
    final series = rowSeries.isEmpty ? w.details.series : rowSeries;
    final rowIsbn = row['isbn'] is String ? (row['isbn'] as String).trim() : '';
    final isbn = w.details.isbn.isEmpty ? rowIsbn : w.details.isbn;
    // Where Grimmory holds a nearest form (ADR-0117): read-only, and a row that does not say leaves what is held.
    final limited = GrimmoryLimit.readAll(row['grimmory_limited']);
    final sameLimited =
        limited == null || listEquals(limited, w.details.grimmoryLimited ?? []);
    if (sameLimited &&
        w.details.status == status &&
        w.details.progress == progress &&
        w.details.audioStatus == audioStatus &&
        w.details.audioProgress == audioProgress &&
        sameGenres &&
        series == w.details.series &&
        isbn == w.details.isbn &&
        taken.sameShelf(w.details)) {
      return;
    }
    await _store.setWorkDetails(
      w.id,
      taken.copyWith(
        status: status,
        progress: progress,
        audioStatus: audioStatus,
        audioProgress: audioProgress,
        genres: genres,
        series: series,
        isbn: isbn,
        grimmoryLimited: limited ?? w.details.grimmoryLimited,
        // `taken` already holds the phone's own ratings where one waits, so the store may take the record as it is
        ratingsFromServer: shelf.ratingsKnown,
      ),
    );
  }

  /// The name of the cover (or poster) file the server holds for a work row, or '' for none.
  static String _coverOf(Map row, Realm realm) {
    final v = realm == Realm.screen ? row['poster_path'] : row['cover_path'];
    return v is String ? v : '';
  }

  /// [held] is whether the server's row says anything of a month and day: an older server's leaves the phone's.
  WorkDraft _workDraft(Fields sf, Work? old, {bool held = true}) {
    final kind = sf['kind']! as String;
    return WorkDraft(
      title: sf['title']! as String,
      kind: kind == 'book'
          ? (old != null && realmOfKind(old.kind) == Realm.book
                ? old.kind
                : WorkKind.book)
          : workKindOf(kind),
      creator: sf['creator']! as String,
      year: sf['year'] as int?,
      yearCirca: sf['circa'] == true,
      monthDay: held ? (sf['month_day'] as String? ?? '') : null,
      language: old?.language ?? '',
    );
  }

  /// Writes the server's version of a work over the phone's, as one write that is not the reader's edit; the work as
  /// it now is.
  Future<Work> _applyWork(Work w, Fields sf, String sfp, {bool held = true}) =>
      _store.bulk(() async {
        final now = await _store.updateWork(
          w.id,
          _workDraft(sf, w, held: held),
        );
        await _store.markWorkSynced(w.id, sfp);
        return now.withSyncedHash(sfp);
      });

  /// Sends [w] over the server's record of it. The second half of the answer is what the two then agree on (see
  /// [PullSync._decideWork]).
  /// [chosen] is the reader picking the phone's side of a conflict, so its month and day are sent over the server's.
  Future<(_Put, String)> _putWork(
    Work w,
    Realm realm,
    int serverId, {
    bool chosen = false,
  }) async {
    var held = false;
    // the server's month and day, where it stands over the phone's
    ({String monthDay, bool mine})? theirs;
    final put = await _write((c) async {
      final path = '${workRoute(realm)}/$serverId';
      // The whole record, because the server's update replaces everything and the phone holds only a few
      // of its fields: read it, write the phone's over it, send it back.
      final cur = await c.getJson(path);
      final body = <String, Object?>{
        if (cur is Map) ...Map<String, Object?>.from(cur),
        'title': w.title,
        if (realm == Realm.screen) ...{
          'director': w.creator,
          'release_year': w.year ?? 0,
          'release_circa': w.year != null && w.yearCirca,
          'media_type': w.kind == WorkKind.film ? 'movie' : w.kind.name,
        } else ...{
          'author': w.creator,
          'published_year': w.year ?? 0,
          'published_circa': w.year != null && w.yearCirca,
        },
      };
      final key = monthDayKey(realm);
      held = cur is Map && cur.containsKey(key);
      if (held && cur is Map) {
        final there = cur[key] is String ? cur[key] as String : '';
        final sources = cur['field_sources'];
        final cleared =
            sources is List &&
            sources.any(
              (s) => s is Map && s['field'] == key && s['source'] == 'manual',
            );
        final sameYear =
            (w.year ?? 0) ==
            (cur[realm == Realm.screen ? 'release_year' : 'published_year'] ??
                0);
        // Left out of the save, the server keeps what it has for the same year. So it is left out unless the phone's
        // is the reader's own, or fills one the server has not got and its reader never decided.
        final keep =
            sameYear &&
            !w.monthDayMine &&
            (w.monthDay.isEmpty || !chosen && (there.isNotEmpty || cleared));
        body.remove(key);
        if (!keep) {
          body[key] = w.monthDay;
          if (w.monthDay.isEmpty && w.monthDayMine) {
            body['sources'] = {key: 'manual'};
          }
        } else if (there != w.monthDay || cleared && there.isEmpty) {
          theirs = (monthDay: there, mine: cleared);
        }
      }
      await c.putJson(path, body);
    });
    var now = w;
    final t = theirs;
    if (put.ok && t != null) {
      now = await _store.bulk(
        () => _store.updateWork(
          w.id,
          w.toDraft(monthDay: t.monthDay, monthDayMine: t.mine),
        ),
      );
    }
    return (put, fingerprint(workFields(now, monthDay: held)));
  }

  // ---- quotes -------------------------------------------------------------------------------------

  /// Brings [rows] (the server's quote rows, with their realm) into the phone's library, after the works step: a
  /// quote hangs on its work's server id. [run] is the library as this sync knows it ([_readQuotes]), and what this
  /// step writes is written into it too.
  Future<void> _quotesStep(
    List<(Realm, Map<String, Object?>)> rows,
    _Tally t,
    _Run run,
  ) async {
    final works = run.works;
    final waiting = run.waiting;
    await pagedWrites(_store, rows, (e) async {
      final (realm, row) = e;
      final id = row['id']! as int;
      if (realm == Realm.loose && (movingRow?.call(id) ?? false)) return null;
      final sf = serverQuoteFields(row, realm);
      final sfp = fingerprint(sf);
      var q = run.quoteBySid[(realm, id)];
      if (q == null) {
        final parent = _parent(row, realm);
        final work = parent == null ? null : run.workBySid[(realm, parent)];
        if ((sf['text']! as String).isEmpty ||
            (realm != Realm.loose && work == null)) {
          t.skipped++;
          return null;
        }
        // A phone quote never sent, that the server already has (same words, same work): the same quote.
        final twin = run.quoteTwins.claim(work?.id, sf['text']! as String);
        if (twin != null) {
          await _store.setQuoteServerId(twin.id, id);
          q = twin.withServerId(id);
          run.putQuote(q);
          run.linked.add(q);
          t.linked++;
        } else {
          final adopted = await _store.adoptQuote(
            draftFromServer(sf, row, work?.id, null),
            id,
            sfp,
          );
          run.putQuote(adopted);
          run.linked.add(adopted);
          run.decidedQuotes.add(adopted.id);
          t.quotesAdded++;
          return _audioHere(adopted, realm, row, work, waiting, t);
        }
      }
      run.decidedQuotes.add(q.id);
      final lf = quoteFields(q, realm);
      final lfp = fingerprint(lf);
      final work = q.workId == null ? null : works[q.workId];
      switch (_decide(q.syncedHash, lfp, sfp)) {
        case _Verdict.same:
          if (q.syncedHash != lfp) {
            await _store.markQuoteSynced(q.id, lfp);
            run.putQuote(q.withSyncedHash(lfp));
          }
        case _Verdict.pull:
          await _applyQuote(q, realm, sf, row, sfp);
          if (run.feed) {
            final now = await _store.quote(q.id);
            if (now != null) run.putQuote(now);
          }
          t.quotesUpdated++;
        case _Verdict.push:
          final phone = q;
          return () async {
            // a push carries the audio time itself, and the row it was made from is out of date after it
            var pushed = false;
            final p = await _putQuote(phone, realm, row);
            if (p.ok) {
              pushed = true;
              await _store.markQuoteSynced(phone.id, lfp);
              run.putQuote(phone.withSyncedHash(lfp));
              t.quotesSent++;
            } else if (!_note(t, 'quote ${phone.id}', p)) {
              return false;
            }
            return _audioStep(
              phone,
              realm,
              row,
              work,
              waiting,
              t,
              send: !pushed,
            );
          };
        case _Verdict.conflict:
          final text = q.text.trim().replaceAll(_spaces, ' ');
          t.conflicts.add(
            SyncConflict(
              isWork: false,
              localId: q.id,
              realm: realm,
              serverId: id,
              title: text.length > 60 ? '${text.substring(0, 60)}…' : text,
              diffs: _diffs(lf, sf),
              serverFields: sf,
              serverRow: row,
            ),
          );
      }
      return _audioHere(q, realm, row, work, waiting, t);
    });
  }

  static final _spaces = RegExp(r'\s+');

  /// Tells the server about what the reader deleted here. A 404 means it is gone already; a refusal is
  /// reported and the item may come back down on the pull that follows; anything else stops the sync.
  Future<void> _sendDeletions(List<PendingDeletion> pending, _Tally t) async {
    for (final d in pending) {
      // A board is deleted with the quotes moved first, which needs the server's board list (see BoardSync).
      if (d.route == '/boards') continue;
      final p = await _write((c) async {
        await c.delete('${d.route}/${d.serverId}');
      });
      if (p.stopped != null) {
        t.stopped = p.stopped;
        return;
      }
      if (p.reason != null) {
        t.refused.add(
          PushRefusal('deleting ${d.route}/${d.serverId}', p.reason!),
        );
      } else if (!p.gone) {
        t.deletedThere++;
      }
      await _store.clearDeletion(d.id);
    }
  }

  /// Applies what was deleted on the server, after a read of the whole library (every list, or every page of the feed
  /// from the start). A quote or work the server no longer lists is removed here only
  /// if it has not been changed here since they last agreed; otherwise it is kept and unlinked, so it goes up
  /// again as new. A work is removed only when no quote is left under it. And if so many are missing that the
  /// server looks wiped (ten or more, and over half of everything linked), nothing is removed: that is a
  /// restore or a mistake, not the reader deleting things.
  ///
  /// [workIds] and [quoteIds] are the server's ids that were read, by realm; [run] is what the sync already read and
  /// wrote (every work by id; every linked quote), so nothing is read again to find what is gone; each one that is gone
  /// is read afresh before it is removed, so an edit made while the sync ran is not lost.
  Future<void> _gone(
    Map<Realm, Set<int>> workIds,
    Map<Realm, Set<int>> quoteIds,
    _Tally t,
    _Run run,
  ) async {
    final works = run.works;
    final goneQuotes = <(int, Realm)>[];
    var linked = 0;
    for (final q in run.linked) {
      if (q.serverId == null) continue;
      linked++;
      final realm = realmOfQuote(q.workId == null ? null : works[q.workId]);
      if (!quoteIds[realm]!.contains(q.serverId)) goneQuotes.add((q.id, realm));
    }
    final goneWorks = <int>[];
    for (final w in works.values) {
      if (w.serverId == null) continue;
      linked++;
      if (!workIds[realmOfKind(w.kind)]!.contains(w.serverId)) {
        goneWorks.add(w.id);
      }
    }
    final gone = goneQuotes.length + goneWorks.length;
    if (gone == 0) return;
    if (gone >= 10 && gone * 2 > linked) {
      t.heldBack += gone;
      return;
    }
    await pagedWrites(_store, goneQuotes, (e) async {
      final (id, realm) = e;
      await _goneQuote(id, realm, t);
      return null;
    });
    if (goneWorks.isEmpty) return;
    final counts = await _store.quoteCounts();
    await pagedWrites(_store, goneWorks, (id) async {
      final w = await _store.work(id);
      if (w == null) return null;
      if ((counts[w.id] ?? 0) == 0 && _unchanged(w)) {
        await _store.dropWork(w.id);
        t.deletedHere++;
      } else {
        await _store.unlinkWork(w.id);
        t.relinked++;
      }
      return null;
    });
  }

  int? _parent(Map row, Realm realm) {
    final v = realm == Realm.book
        ? row['book_id']
        : realm == Realm.screen
        ? row['movie_id']
        : null;
    return v is int ? v : null;
  }

  /// Writes the server's version of a quote over the phone's, as one write that is not the reader's edit.
  Future<void> _applyQuote(
    Quote q,
    Realm realm,
    Fields sf,
    Map row,
    String sfp,
  ) => _store.bulk(() async {
    await _store.updateQuote(q.id, draftFromServer(sf, row, q.workId, q));
    await _store.markQuoteSynced(q.id, sfp);
  });

  /// The server's own row with the phone's fields written over it, so a sticker or a chapter number the
  /// phone never held survives the edit.
  Future<_Put> _putQuote(Quote q, Realm realm, Map<String, Object?> row) =>
      _write((c) async {
        final body = quoteBody(q, realm, row);
        // the audio time the phone holds goes up when the server has none; one the server holds is left as it is
        if (realm == Realm.book &&
            q.audio != null &&
            QuoteAudio.fromJson(row['audio']) == null &&
            serverHasQuoteAudio(_controller.check?.capabilities)) {
          body['audio'] = q.audio!.toJson();
        }
        await c.putJson('${quoteRoute(realm)}/${row['id']}', body);
      });

  // ---- shared -------------------------------------------------------------------------------------

  Future<_Put> _write(Future<void> Function(ApiClient c) run) async {
    try {
      final done = await _controller.withClient((c) async {
        await run(c);
        return true;
      });
      return done == null
          ? const _Put(stopped: ApiFailure.unauthorised)
          : const _Put();
    } on ApiException catch (e) {
      if (e.status == 404) return const _Put(gone: true);
      if (e.status == 400 || e.status == 409) {
        return _Put(reason: e.detail.isEmpty ? 'refused' : e.detail);
      }
      return _Put(stopped: e.failure);
    }
  }

  /// Files a failed write in [t]. Returns false when the sync must stop.
  bool _note(_Tally t, String what, _Put p) {
    if (p.stopped != null) {
      t.stopped = p.stopped;
      return false;
    }
    if (p.gone) {
      t.gone++;
    } else {
      t.refused.add(PushRefusal(what, p.reason ?? 'refused'));
    }
    return true;
  }

  static Map<String, String> get _labels => {
    'text': tx('app.pull_sync.words'),
    'translation': tx('common.field.translation.label'),
    'language': tx('common.field.language.label'),
    'speaker': tx('common.field.speaker.label'),
    'chapter': tx('board.sort.chapter.label'),
    'location': tx('common.field.place.label'),
    'note': tx('common.field.note.label'),
    'color': tx('common.field.colour.label'),
    'favorite': tx('common.field.favourite.label'),
    'tags': tx('common.field.tags.label'),
    'kind': tx('quotes.form.kind.label'),
    'title': tx('common.field.title.label'),
    'creator': 'By',
    'year': tx('common.field.year.label'),
  };

  static String _show(Object? v) {
    if (v is bool) return v ? 'yes' : 'no';
    if (v is List) return v.isEmpty ? '(none)' : v.join(', ');
    if (v == null || (v is String && v.isEmpty)) return '(none)';
    return '$v';
  }

  List<FieldDiff> _diffs(Fields phone, Fields server) {
    // a year reads as it does everywhere: "375 BCE", never "-375"
    String said(String k, Object? v) =>
        k == 'year' && v is int && v != 0 ? yearText(v) : _show(v);
    // the year and its month and day are one date, said once
    String date(Fields f) {
      final y = f['year'];
      if (y is! int) return _show(null);
      final md = f['month_day'];
      return dateWords(PartialDate.ofWork(y, md is String ? md : '')!);
    }

    final dated =
        _show(phone['month_day']) != _show(server['month_day']) &&
        _show(phone['year']) == _show(server['year']);
    return [
      for (final k in phone.keys)
        if (k != 'month_day')
          if (k == 'year' &&
              (dated ||
                  _show(phone[k]) != _show(server[k]) &&
                      (phone.containsKey('month_day') ||
                          server.containsKey('month_day'))))
            FieldDiff(_labels[k]!, date(phone), date(server))
          else if (_show(phone[k]) != _show(server[k]))
            FieldDiff(_labels[k] ?? k, said(k, phone[k]), said(k, server[k])),
    ];
  }

  // ---- resolving a conflict ---------------------------------------------------------------------

  /// Applies the reader's choice for one conflict. Returns null when it worked, or a plain sentence saying
  /// why it did not (the conflict then stays, and the next sync finds it again).
  Future<String?> resolve(SyncConflict c, ConflictSide side) async {
    try {
      if (c.isWork) {
        final w = await _store.work(c.localId);
        if (w == null) return tx('app.pull_sync.work_gone');
        if (side == ConflictSide.server) {
          await _applyWork(
            w,
            c.serverFields,
            fingerprint(c.serverFields),
            held: c.serverRow.containsKey(monthDayKey(c.realm)),
          );
          return null;
        }
        final (p, agreed) = await _putWork(
          w,
          c.realm,
          c.serverId,
          chosen: true,
        );
        if (!p.ok) return _why(p);
        await _store.markWorkSynced(w.id, agreed);
        return null;
      }
      final q = await _store.quote(c.localId);
      if (q == null) return tx('app.pull_sync.quote_gone');
      if (side == ConflictSide.server) {
        await _applyQuote(
          q,
          c.realm,
          c.serverFields,
          c.serverRow,
          fingerprint(c.serverFields),
        );
        return null;
      }
      final p = await _putQuote(q, c.realm, c.serverRow);
      if (!p.ok) return _why(p);
      await _store.markQuoteSynced(q.id, fingerprint(quoteFields(q, c.realm)));
      return null;
    } on LibraryException catch (e) {
      return e.message;
    }
  }

  static String _why(_Put p) {
    if (p.gone) return tx('app.pull_sync.the_server_no_longer_has_it');
    if (p.reason != null) {
      return tx('app.pull_sync.refused_it', {'reason': p.reason});
    }
    return switch (p.stopped) {
      ApiFailure.network || ApiFailure.timeout => tx(
        'app.admin_service.the_server_could_not_be_reached',
      ),
      ApiFailure.unauthorised => tx('app.pull.the_server_does_not_accept_this'),
      ApiFailure.rateLimited => tx('app.pull_sync.the_server_asked_the_app_to'),
      ApiFailure.forbidden => tx(
        'app.pull_sync.this_account_is_not_allowed_to',
      ),
      _ => tx('app.pull_sync.the_server_answered_with_an_error'),
    };
  }
}
