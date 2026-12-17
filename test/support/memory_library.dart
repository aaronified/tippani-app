import 'package:tippani/library/search_match.dart' show workMatches;
import 'package:tippani/library/works_index.dart';
import 'package:tippani/search/search_terms.dart';
import 'package:tippani/search/typo_correct.dart';

import 'dart:async';

import 'package:tippani/library/bulk_ops.dart' show QuoteAsDraft;
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/kind_fields.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/sync/fingerprint.dart';

/// A [LibraryStore] with no I/O, for widget tests: real SQLite work cannot be driven by a widget test's fake
/// clock (its futures never complete), so the screens are tested against this and the store itself against
/// real SQLite in `library_store_test.dart`. It mirrors the real store's rules that a screen shows (a title or
/// words are required, a quote's tags are trimmed and de-duplicated, a deleted work takes its quotes) but
/// searches word by word, as the store does.
class MemoryLibrary implements LibraryStore {
  MemoryLibrary({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.utc(2026, 11, 6, 8));

  final DateTime Function() _clock;
  final _works = <int, Work>{};
  final _quotes = <int, Quote>{};
  var _next = 1;
  final _boards = <int, Board>{};
  var _nextBoard = 1;
  final _filed = <int, int?>{};
  final _deletions = <PendingDeletion>[];
  var _deletionId = 1;
  var _quiet = false;
  final _changes = StreamController<void>.broadcast(sync: true);
  final _updates = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<void> get updates => _updates.stream;

  /// Every read a screen made of this library, by method, in order: what a test counts when it asks how many times
  /// a screen loaded (`library.reads.where((r) => r == 'quotes')`), the way a reader would notice a slow screen.
  final reads = <String>[];

  /// While a [bulk] runs: whether it is the reader's edit, and whether anything was written.
  ({bool edit, bool wrote})? _bulk;

  void _notify() {
    if (_quiet) return _wrote();
    final b = _bulk;
    if (b != null) {
      _bulk = (edit: b.edit, wrote: true);
      return;
    }
    _changes.add(null);
    _updates.add(null);
  }

  /// A write that is not the reader's edit: noted for the end of a [bulk], silent outside one (as the store is).
  void _wrote() {
    final b = _bulk;
    if (b != null) _bulk = (edit: b.edit, wrote: true);
  }

  @override
  Future<T> bulk<T>(Future<T> Function() body, {bool edit = false}) async {
    final outer = _bulk;
    if (outer != null) {
      if (edit) _bulk = (edit: true, wrote: outer.wrote);
      return body();
    }
    // a failure takes back everything the body wrote, as the store's transaction does
    final works = Map.of(_works), quotes = Map.of(_quotes);
    final boards = Map.of(_boards), filed = Map.of(_filed);
    final deletions = List.of(_deletions);
    _bulk = (edit: edit, wrote: false);
    try {
      final r = await body();
      final b = _bulk!;
      _bulk = null;
      if (b.wrote) {
        if (b.edit) _changes.add(null);
        _updates.add(null);
      }
      return r;
    } catch (_) {
      _bulk = null;
      _works
        ..clear()
        ..addAll(works);
      _quotes
        ..clear()
        ..addAll(quotes);
      _boards
        ..clear()
        ..addAll(boards);
      _filed
        ..clear()
        ..addAll(filed);
      _deletions
        ..clear()
        ..addAll(deletions);
      rethrow;
    }
  }

  @override
  Future<WorksIndex> worksIndex() async {
    reads.add('worksIndex');
    return WorksIndex(await _sortedWorks());
  }

  Future<List<Work>> _sortedWorks() async => _works.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  @override
  Future<Map<WorkKind, ({int works, int quotes})>> kindCounts() async {
    reads.add('kindCounts');
    final works = <WorkKind, int>{}, quotes = <WorkKind, int>{};
    for (final w in _works.values) {
      works[w.kind] = (works[w.kind] ?? 0) + 1;
    }
    for (final q in _quotes.values) {
      final w = _works[q.workId];
      if (w != null) quotes[w.kind] = (quotes[w.kind] ?? 0) + 1;
    }
    return {
      for (final k in {...works.keys, ...quotes.keys})
        k: (works: works[k] ?? 0, quotes: quotes[k] ?? 0),
    };
  }

  @override
  Future<Work> addWork(WorkDraft d) async {
    final title = d.title.trim();
    if (title.isEmpty) throw const LibraryException('a work needs a title');
    final now = _clock();
    final w = Work(
      id: _next++,
      kind: d.kind,
      title: title,
      creator: d.creator.trim(),
      year: d.year,
      yearCirca: d.year != null && d.yearCirca,
      language: d.language.trim(),
      createdAt: now,
      updatedAt: now,
    );
    _works[w.id] = w;
    _notify();
    return w;
  }

  @override
  Future<Work?> work(int id) async {
    reads.add('work');
    return _works[id];
  }

  @override
  Future<Work> updateWork(int id, WorkDraft d) async {
    final old = _works[id];
    if (old == null) throw const LibraryException('no such work');
    final title = d.title.trim();
    if (title.isEmpty) throw const LibraryException('a work needs a title');
    final updated = Work(
      id: id,
      kind: d.kind,
      title: title,
      creator: d.creator.trim(),
      year: d.year,
      yearCirca: d.year != null && d.yearCirca,
      language: d.language.trim(),
      createdAt: old.createdAt,
      updatedAt: _clock(),
      serverId: old.serverId,
      syncedHash: old.syncedHash,
      cover: old.cover,
      details: old.details,
    );
    _works[id] = updated;
    _notify();
    return updated;
  }

  @override
  Future<void> deleteWork(int id) async {
    final w = _works[id];
    if (w != null) {
      final realm = realmOfKind(w.kind);
      if (w.serverId != null) _remember(workRoute(realm), w.serverId!);
      for (final q in _quotes.values.where((q) => q.workId == id)) {
        if (q.serverId != null) _remember(quoteRoute(realm), q.serverId!);
      }
    }
    await dropWork(id);
    _notify();
  }

  void _remember(String route, int serverId) =>
      _deletions.add(PendingDeletion(_deletionId++, route, serverId));

  @override
  Future<void> dropWork(int id) async {
    _wrote();
    _works.remove(id);
    _quotes.removeWhere((_, q) => q.workId == id);
  }

  @override
  Future<void> dropQuote(int id) async {
    _wrote();
    _quotes.remove(id);
  }

  @override
  Future<List<PendingDeletion>> pendingDeletions() async => List.of(_deletions);

  @override
  Future<void> clearDeletion(int id) async {
    _wrote();
    _deletions.removeWhere((d) => d.id == id);
  }

  @override
  Future<void> unlinkWork(int id) async {
    _wrote();
    final w = _works[id];
    if (w != null) _works[id] = w.withServerId(null).withSyncedHash(null);
  }

  @override
  Future<void> unlinkQuote(int id) async {
    _wrote();
    final q = _quotes[id];
    if (q != null) _quotes[id] = q.withServerId(null).withSyncedHash(null);
    _audioOnServer.remove(id);
  }

  @override
  Future<List<Work>> works({WorkKind? kind, String query = ''}) async {
    reads.add('works');
    return [
      for (final w in _works.values)
        if ((kind == null || w.kind == kind) &&
            (query.trim().isEmpty || workMatches(w, query)))
          w,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  List<String> _cleanTags(List<String> raw) {
    final seen = <String>{};
    return [
      for (final t in raw)
        if (t.trim().isNotEmpty && seen.add(t.trim().toLowerCase())) t.trim(),
    ];
  }

  Quote _make(int id, QuoteDraft d, DateTime created, [Quote? old]) {
    final text = d.text.trim();
    if (text.isEmpty) throw const LibraryException('a quote needs its words');
    if (d.workId != null && !_works.containsKey(d.workId)) {
      throw const LibraryException('no such work');
    }
    return Quote(
      id: id,
      workId: d.workId,
      text: text,
      translation: d.translation.trim(),
      language: d.language.trim(),
      speaker: d.speaker.trim(),
      chapter: d.chapter.trim(),
      location: d.location.trim(),
      note: d.note.trim(),
      color: quoteColors.contains(d.color) ? d.color : 'yellow',
      favorite: d.favorite,
      notedAt: d.notedAt ?? _clock(),
      source: d.source,
      createdAt: created,
      updatedAt: _clock(),
      tags: _cleanTags(d.tags)
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      serverId: old?.serverId,
      syncedHash: old?.syncedHash,
      boardId: d.workId == null && _boards.containsKey(d.boardId)
          ? d.boardId
          : null,
      // like the real store: a draft with no audio keeps what the quote has
      audio: d.audio ?? old?.audio,
      kindFields: d.kindFields ?? old?.kindFields ?? KindFields.none,
    );
  }

  @override
  Future<Quote> addQuote(QuoteDraft d) async {
    final q = _make(_next++, d, _clock());
    _quotes[q.id] = q;
    _notify();
    return q;
  }

  @override
  Future<Quote?> quote(int id) async => _quotes[id];

  @override
  Future<Quote> updateQuote(int id, QuoteDraft d) async {
    final old = _quotes[id];
    if (old == null) throw const LibraryException('no such quote');
    final q = _quotes[id] = _make(id, d, old.createdAt, old);
    _notify();
    return q;
  }

  @override
  Future<void> deleteQuote(int id) async {
    final q = _quotes[id];
    if (q != null && q.serverId != null) {
      final w = q.workId == null ? null : _works[q.workId];
      _remember(quoteRoute(realmOfQuote(w)), q.serverId!);
    }
    _quotes.remove(id);
    _notify();
  }

  @override
  Future<bool> undeleteQuote(Quote gone) async {
    final sid = gone.serverId;
    final w = gone.workId == null ? null : _works[gone.workId];
    final route = quoteRoute(realmOfQuote(w));
    final i = sid == null
        ? -1
        : _deletions.indexWhere((d) => d.route == route && d.serverId == sid);
    if (i < 0) {
      await addQuote(gone.toDraft());
      return sid == null;
    }
    _deletions.removeAt(i);
    _quotes[gone.id] = _make(gone.id, gone.toDraft(), gone.createdAt, gone);
    _notify();
    return true;
  }

  @override
  Future<void> setFavorite(int id, bool favorite) async {
    final q = _quotes[id];
    if (q == null) return;
    _quotes[id] = _make(
      id,
      QuoteDraft(
        text: q.text,
        workId: q.workId,
        translation: q.translation,
        language: q.language,
        speaker: q.speaker,
        chapter: q.chapter,
        location: q.location,
        note: q.note,
        color: q.color,
        favorite: favorite,
        notedAt: q.notedAt,
        source: q.source,
        tags: q.tags,
        boardId: q.boardId,
      ),
      q.createdAt,
      q,
    );
  }

  @override
  Future<void> setQuoteAudio(int id, QuoteAudio audio) async {
    _wrote();
    final q = _quotes[id];
    if (q == null) return;
    _quotes[id] = Quote(
      id: q.id,
      workId: q.workId,
      text: q.text,
      translation: q.translation,
      language: q.language,
      speaker: q.speaker,
      chapter: q.chapter,
      location: q.location,
      note: q.note,
      color: q.color,
      favorite: q.favorite,
      notedAt: q.notedAt,
      source: q.source,
      createdAt: q.createdAt,
      updatedAt: q.updatedAt,
      tags: q.tags,
      serverId: q.serverId,
      syncedHash: q.syncedHash,
      boardId: q.boardId,
      audio: audio,
      kindFields: q.kindFields,
    );
  }

  @override
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
    int? limit,
    int offset = 0,
  }) async {
    reads.add('quotes');
    final all = _matching(
      workId: workId,
      query: query,
      favouritesOnly: favouritesOnly,
      tag: tag,
      boardId: boardId,
      unfiled: unfiled,
      standalone: standalone,
      onThisDay: onThisDay,
    );
    final page = all.skip(offset);
    return (limit == null ? page : page.take(limit)).toList();
  }

  @override
  Future<int> countQuotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
  }) async {
    reads.add('countQuotes');
    return _matching(
      workId: workId,
      query: query,
      favouritesOnly: favouritesOnly,
      tag: tag,
      boardId: boardId,
      unfiled: unfiled,
      standalone: standalone,
      onThisDay: onThisDay,
    ).length;
  }

  List<Quote> _matching({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
  }) {
    final terms = searchTerms(query);
    final day = onThisDay?.toLocal();
    bool matches(Quote q) {
      if (day != null) {
        final n = q.notedAt.toLocal();
        if (n.month != day.month || n.day != day.day || n.year == day.year) {
          return false;
        }
      }
      if (workId != null && q.workId != workId) return false;
      if (standalone && q.workId != null) return false;
      if (favouritesOnly && !q.favorite) return false;
      if (boardId != null && q.boardId != boardId) return false;
      if (unfiled && q.boardId != null) return false;
      if (tag != null &&
          !q.tags.any((t) => t.toLowerCase() == tag.trim().toLowerCase())) {
        return false;
      }
      final w = q.workId == null ? null : _works[q.workId];
      return allTermsIn([
        q.text,
        q.translation,
        q.note,
        q.speaker,
        w?.title ?? '',
        w?.creator ?? '',
        ...q.tags,
      ], terms);
    }

    return _quotes.values.where(matches).toList()..sort((a, b) {
      final c = b.notedAt.compareTo(a.notedAt);
      return c != 0 ? c : b.id.compareTo(a.id);
    });
  }

  @override
  Future<List<Quote>> quotesByServerId(int serverId) async => [
    for (final q in _quotes.values)
      if (q.serverId == serverId) q,
  ];

  @override
  Future<List<String>> speakers({int? workId}) async {
    final seen = <String>{};
    return [
      for (final q in _matching(workId: workId))
        if (q.speaker.isNotEmpty && seen.add(q.speaker)) q.speaker,
    ];
  }

  @override
  Future<List<String>> quoteLanguages() async => {
    for (final q in _quotes.values)
      if (q.language.isNotEmpty) q.language,
  }.toList()..sort();

  @override
  Future<Map<String, int>> tagCounts() async {
    final out = <String, int>{};
    final spelling = <String, String>{};
    for (final q in _quotes.values) {
      for (final t in q.tags) {
        final key = spelling.putIfAbsent(t.toLowerCase(), () => t);
        out[key] = (out[key] ?? 0) + 1;
      }
    }
    return out;
  }

  @override
  Future<SearchVocabularyIndex> typoVocabulary(
    List<SearchTerm> terms, {
    bool includeQuotes = true,
  }) async {
    reads.add('typoVocabulary');
    return SearchVocabularyIndex.fromLibrary(
      await _sortedWorks(),
      includeQuotes ? _quotes.values : const <Quote>[],
    );
  }

  @override
  Future<List<String>> tags() async {
    final all = {for (final q in _quotes.values) ...q.tags}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return all;
  }

  @override
  Future<Map<int, ({bool cover, bool details})>> worksLackingMetadata() async {
    reads.add('worksLackingMetadata');
    return {
      for (final w in _works.values)
        if (w.cover.isEmpty || w.details.isEmpty)
          w.id: (cover: w.cover.isEmpty, details: w.details.isEmpty),
    };
  }

  @override
  Future<Map<int, int>> quoteCounts() async {
    final m = <int, int>{};
    for (final q in _quotes.values) {
      final w = q.workId;
      if (w != null) m[w] = (m[w] ?? 0) + 1;
    }
    return m;
  }

  @override
  Future<LibraryCounts> counts() async => LibraryCounts(
    works: _works.length,
    quotes: _quotes.length,
    favourites: _quotes.values.where((q) => q.favorite).length,
    tags: (await tags()).length,
  );

  @override
  Future<List<Work>> unsyncedWorks() async => [
    for (final w in _works.values)
      if (w.serverId == null) w,
  ]..sort((a, b) => a.id.compareTo(b.id));

  @override
  Future<List<Quote>> unsyncedQuotes() async => [
    for (final q in _quotes.values)
      if (q.serverId == null) q,
  ]..sort((a, b) => a.id.compareTo(b.id));

  @override
  Future<void> setWorkServerId(int id, int serverId) async {
    _wrote();
    final w = _works[id];
    if (w != null) _works[id] = w.withServerId(serverId);
  }

  @override
  Future<void> setQuoteServerId(int id, int serverId) async {
    _wrote();
    final q = _quotes[id];
    if (q != null) _quotes[id] = q.withServerId(serverId);
  }

  @override
  Future<List<Board>> boards() async => [
    for (final b in _boards.values)
      Board(
        id: b.id,
        name: b.name,
        color: b.color,
        quotes: _quotes.values.where((q) => q.boardId == b.id).length,
        serverId: b.serverId,
        syncedHash: b.syncedHash,
        serverRow: b.serverRow,
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  void _checkBoardName(String name, {int? except}) {
    final n = name.trim();
    if (n.isEmpty) throw const LibraryException('a board needs a name');
    if (_boards.values.any(
      (b) => b.id != except && b.name.toLowerCase() == n.toLowerCase(),
    )) {
      throw const LibraryException('a board with that name already exists');
    }
  }

  @override
  Future<Board> addBoard(String name, {String color = ''}) async {
    _checkBoardName(name);
    final b = Board(
      id: _nextBoard++,
      name: name.trim(),
      color: quoteColors.contains(color) ? color : '',
    );
    _boards[b.id] = b;
    _notify();
    return b;
  }

  @override
  Future<void> renameBoard(int id, String name) async {
    final b = _boards[id];
    if (b == null) throw const LibraryException('no such board');
    _checkBoardName(name, except: id);
    _boards[id] = _board(b, name: name.trim());
    _notify();
  }

  @override
  Future<void> recolourBoard(int id, String color) async {
    final b = _boards[id];
    if (b == null) return;
    _boards[id] = _board(b, color: quoteColors.contains(color) ? color : '');
    _notify();
  }

  Board _board(
    Board b, {
    String? name,
    String? color,
    int? serverId,
    String? hash,
    Map? row,
  }) => Board(
    id: b.id,
    name: name ?? b.name,
    color: color ?? b.color,
    serverId: serverId ?? b.serverId,
    syncedHash: hash ?? b.syncedHash,
    serverRow: row == null ? b.serverRow : Map<String, Object?>.from(row),
  );

  @override
  Future<void> linkBoard(int id, int serverId, String hash, Map row) async {
    _wrote();
    final b = _boards[id];
    if (b != null) {
      _boards[id] = _board(b, serverId: serverId, hash: hash, row: row);
    }
  }

  @override
  Future<Board> adoptBoard(
    String name,
    String color,
    int serverId,
    String hash,
    Map row,
  ) async {
    _wrote();
    final b = Board(
      id: _nextBoard++,
      name: name,
      color: quoteColors.contains(color) ? color : '',
      serverId: serverId,
      syncedHash: hash,
      serverRow: Map<String, Object?>.from(row),
    );
    _boards[b.id] = b;
    return b;
  }

  @override
  Future<void> applyBoard(
    int id,
    String name,
    String color,
    String hash,
    Map row,
  ) async {
    _wrote();
    final b = _boards[id];
    if (b != null) {
      _boards[id] = _board(
        b,
        name: name,
        color: quoteColors.contains(color) ? color : '',
        hash: hash,
        row: row,
      );
    }
  }

  @override
  Future<void> unlinkBoard(int id) async {
    _wrote();
    final b = _boards[id];
    if (b != null) {
      _boards[id] = Board(id: b.id, name: b.name, color: b.color);
    }
  }

  @override
  Future<void> dropBoard(int id) async {
    _wrote();
    _boards.remove(id);
    for (final q in _quotes.values.where((q) => q.boardId == id).toList()) {
      _quotes[q.id] = q.withBoard(null);
    }
  }

  @override
  Future<List<Filing>> filings() async => [
    for (final q in _quotes.values)
      if (q.workId == null && q.serverId != null)
        Filing(
          quoteId: q.id,
          quoteServerId: q.serverId!,
          boardId: q.boardId,
          boardServerId: q.boardId == null
              ? null
              : _boards[q.boardId]?.serverId,
          agreed: _filed[q.id],
        ),
  ];

  @override
  Future<void> setQuoteBoard(int quoteId, int? boardId) async {
    _wrote();
    final q = _quotes[quoteId];
    if (q != null) _quotes[quoteId] = q.withBoard(boardId);
  }

  @override
  Future<void> markQuoteFiled(int quoteId, int? serverBoard) async {
    _wrote();
    _filed[quoteId] = serverBoard;
  }

  @override
  Future<void> deleteBoard(int id) async {
    final sid = _boards[id]?.serverId;
    if (sid != null) _remember('/boards', sid);
    _boards.remove(id);
    for (final q in _quotes.values.where((q) => q.boardId == id).toList()) {
      _quotes[q.id] = Quote(
        id: q.id,
        workId: q.workId,
        text: q.text,
        translation: q.translation,
        language: q.language,
        speaker: q.speaker,
        chapter: q.chapter,
        location: q.location,
        note: q.note,
        color: q.color,
        favorite: q.favorite,
        notedAt: q.notedAt,
        source: q.source,
        createdAt: q.createdAt,
        updatedAt: q.updatedAt,
        tags: q.tags,
        serverId: q.serverId,
        syncedHash: q.syncedHash,
        audio: q.audio,
        kindFields: q.kindFields,
      );
    }
    _notify();
  }

  @override
  Future<void> setWorkDetails(int id, WorkDetails details) async {
    _wrote();
    final w = _works[id];
    if (w != null) {
      _works[id] = w.withDetails(details.mergedOver(w.details));
    }
  }

  @override
  Future<void> setWorkRating(int id, int halves) async {
    _wrote();
    final w = _works[id];
    if (w != null) {
      _works[id] = w.withDetails(
        w.details.copyWith(rating: halves.clamp(0, 10)),
      );
    }
  }

  @override
  Future<void> setWorkAudioRating(int id, int halves) async {
    _wrote();
    final w = _works[id];
    if (w != null) {
      _works[id] = w.withDetails(
        w.details.copyWith(audioRating: halves.clamp(0, 10)),
      );
    }
  }

  @override
  Future<void> setWorkCover(int id, String name) async {
    _wrote();
    final w = _works[id];
    if (w != null) _works[id] = w.withCover(name);
  }

  @override
  Future<void> markWorkSynced(int id, String hash) async {
    _wrote();
    final w = _works[id];
    if (w != null) _works[id] = w.withSyncedHash(hash);
  }

  @override
  Future<void> markQuoteSynced(int id, String hash) async {
    _wrote();
    final q = _quotes[id];
    if (q != null) _quotes[id] = q.withSyncedHash(hash);
  }

  @override
  Future<Work> adoptWork(WorkDraft d, int serverId, String hash) async {
    _quiet = true;
    final w = (await addWork(d)).withServerId(serverId).withSyncedHash(hash);
    _quiet = false;
    return _works[w.id] = w;
  }

  @override
  Future<Quote> adoptQuote(QuoteDraft d, int serverId, String hash) async {
    _quiet = true;
    final q = (await addQuote(d)).withServerId(serverId).withSyncedHash(hash);
    _quiet = false;
    return _quotes[q.id] = q;
  }

  @override
  Future<Map<String, Object?>> exportAll() async => {
    'version': SqliteLibraryStore.schemaVersion,
    'works': [for (final w in _works.values) w.toJson()],
    'quotes': [for (final q in _quotes.values) q.toJson()],
  };

  /// The incremental sync's kept place and whose it is (ADR-0073).
  (String, String)? _cursor;

  @override
  Future<String?> syncCursor(String owner) async =>
      _cursor?.$1 == owner ? _cursor!.$2 : null;

  @override
  Future<void> setSyncCursor(String owner, String cursor) async =>
      _cursor = (owner, cursor);

  @override
  Future<void> forgetSyncCursor() async => _cursor = null;

  /// The quotes whose audio time the server is known to hold.
  final _audioOnServer = <int>{};

  @override
  Future<void> setQuoteAudioOnServer(int id, bool held) async =>
      held ? _audioOnServer.add(id) : _audioOnServer.remove(id);

  @override
  Future<Set<int>> quotesAudioNotOnServer() async => {
    for (final q in _quotes.values)
      if (q.serverId != null &&
          q.audio != null &&
          !_audioOnServer.contains(q.id))
        q.id,
  };

  @override
  Future<void> replaceAll(Map<String, Object?> data) async =>
      throw UnimplementedError('replaceAll');
}
