/// The doors to a work's lookups (adding it, linking it, finding a cover, checking its details, fetching its cast),
/// each asking the paired
/// server first and this phone when there is no server, or it cannot be reached, or it fails (ADR-0156). A server that
/// answers, "nothing found" included, has the last word.
library;

import 'dart:typed_data';

import '../api/api_client.dart';
import '../api/offline_writes.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../library/models.dart';
import '../metadata/metadata_service.dart';
import '../sync/fingerprint.dart';
import '../tools/cover_search.dart';
import '../tools/work_edit_service.dart';
import '../tools/work_lookup.dart';
import 'books.dart';
import 'casts.dart';
import 'check.dart';
import 'films.dart';
import 'lookup_http.dart';
import 'lookups.dart';
import 'pictures.dart';
import 'text.dart';

/// Asks [server] when [paired], and [phone] when there is no server to ask or [server] could not do it.
class _Turn {
  bool byPhone = false;
  String warning = '';

  Future<T> call<T>(
    bool paired,
    Future<T> Function() server,
    Future<T> Function() phone,
  ) async {
    byPhone = false;
    warning = '';
    if (paired) {
      try {
        return await server();
      } on ServerException catch (e) {
        if (!phoneShouldTry(e)) rethrow;
      }
    }
    byPhone = true;
    return phone();
  }
}

/// A work's kind as a book or one of the screen kinds.
bool _book(WorkKind k) => !isScreenKind(k);

/// The screen search for [kind]: games from IGDB and Wikidata, films and shows from TheTVDB and TMDB.
Future<FilmSearch> _screenSearch(
  PhoneLookups phone,
  WorkKind kind,
  String title,
  int year,
) async => kind == WorkKind.game
    ? (hits: await phone.games(title, year: year), warning: '')
    : phone.films(title, year: year, show: kind == WorkKind.show);

class FallbackWorkLookup implements WorkLookup, PhoneLooks {
  FallbackWorkLookup(this.server, this.phone);

  final WorkLookup server;
  final PhoneLookups phone;
  final _turn = _Turn();

  @override
  bool get available => true;
  @override
  bool get foundByPhone => _turn.byPhone;
  @override
  String get warning => _turn.warning;

  @override
  Future<List<WorkMatch>> find(
    WorkKind kind,
    String title, {
    String creator = '',
  }) => _turn.call(
    server.available,
    () => server.find(kind, title, creator: creator),
    () async {
      if (_book(kind)) {
        return [
          for (final h in await phone.books(title: title, author: creator))
            if (h.title.isNotEmpty)
              WorkMatch(
                title: h.title,
                creator: h.author,
                year: h.publishedYear > 0 ? h.publishedYear : null,
                monthDay: h.publishedMd,
              ),
        ];
      }
      final found = await _screenSearch(phone, kind, title, 0);
      _turn.warning = found.warning;
      return [
        for (final h in found.hits)
          if (h.title.isNotEmpty)
            WorkMatch(
              title: h.title,
              creator: '',
              year: h.year > 0 ? h.year : null,
              monthDay: h.monthDay,
            ),
      ];
    },
  );
}

/// How many pictures the suppliers that search for them may add.
const _maxPictures = 18;

class FallbackCoverSearch implements CoverSearch, PhoneLooks {
  FallbackCoverSearch(this.server, this.phone);

  final CoverSearch server;
  final PhoneLookups phone;
  final _turn = _Turn();

  /// The pictures this phone found, which it fetches itself.
  final _mine = <String>{};

  @override
  bool get available => true;
  @override
  bool get foundByPhone => _turn.byPhone;
  @override
  String get warning => _turn.warning;

  @override
  Future<List<CoverOption>> find({
    required WorkKind kind,
    String title = '',
    String creator = '',
    String isbn = '',
    int? year,
  }) => _turn.call(
    server.available,
    () => server.find(
      kind: kind,
      title: title,
      creator: creator,
      isbn: isbn,
      year: year,
    ),
    () => _find(kind, title.trim(), creator.trim(), isbn.trim(), year ?? 0),
  );

  Future<List<CoverOption>> _find(
    WorkKind kind,
    String title,
    String creator,
    String isbn,
    int year,
  ) async {
    await phone.ready();
    final out = <CoverOption>[];
    final seen = <String>{};
    void add(String url, String source, [String thumb = '']) {
      if (url.isEmpty || !seen.add(url)) return;
      _mine.add(url);
      out.add(
        CoverOption(url: url, source: coverSourceName(source), thumb: thumb),
      );
    }

    // the catalogues' own art first
    ServerException? problem;
    try {
      if (_book(kind)) {
        if ('$title$creator$isbn'.isNotEmpty) {
          for (final h in await phone.books(
            title: title,
            author: creator,
            isbn: isbn,
          )) {
            final from = h.sources['cover'] ?? '';
            add(
              h.coverUrl,
              from.isNotEmpty
                  ? from
                  : (h.source == 'openlibrary' ? h.source : 'google'),
            );
          }
        }
      } else if (title.isNotEmpty) {
        final found = await _screenSearch(phone, kind, title, year);
        _turn.warning = found.warning;
        for (final h in found.hits) {
          add(h.poster, h.source);
        }
      }
    } on LookupProblem catch (e) {
      problem = e;
    }

    // then the suppliers that search for pictures: a failure of one is not worth an error over the others
    var more = 0;
    Future<void> tier(Future<List<PictureHit>> Function() ask) async {
      if (more >= _maxPictures) return;
      try {
        for (final p in await ask()) {
          if (more >= _maxPictures) break;
          final before = out.length;
          add(
            p.url,
            p.source == 'google' ? 'google-images' : p.source,
            p.thumb,
          );
          more += out.length - before;
        }
      } on LookupError {
        // the other suppliers' answers stand
      }
    }

    final query = _query(kind, title, creator, year);
    if (_book(kind)) {
      await tier(
        () async => [
          for (final u in amazonCoverUrls(isbn))
            if (await imageIsReal(phone.web, u)) PictureHit(u, 'amazon'),
        ],
      );
    }
    if (title.isNotEmpty) {
      await tier(
        () => googleImageScrape(
          phone.web,
          query,
          enabled: phone.keys.googleScrape,
        ),
      );
      await tier(
        () => amazonImageSearch(
          phone.web,
          query,
          cookie: phone.key('amazon_cookie'),
          domain: phone.key('amazon_domain'),
        ),
      );
    }
    if (out.isEmpty && problem != null) throw problem;
    return out;
  }

  static String _query(WorkKind kind, String title, String creator, int year) =>
      [
        title,
        if (_book(kind)) ...[
          if (creator.isNotEmpty) creator,
          'book cover',
        ] else if (kind == WorkKind.game)
          'game cover art'
        else
          '${kind == WorkKind.show ? 'tv series' : 'movie'} poster',
        if (year > 0) '$year',
      ].join(' ');

  @override
  Future<Uint8List> download(String url) async => _mine.contains(url)
      ? fetchTypedPicture(phone.web, url)
      : server.download(url);
}

/// The picture at [url], fetched by this phone as the server fetches one a reader chose: any host, a JPG, PNG, WebP or
/// GIF by its bytes, at most 10 MB.
Future<Uint8List> fetchTypedPicture(LookupHttp web, String url) async {
  final uri = Uri.tryParse(url);
  ServerException no(String key) => ServerException(tx(key));
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    throw no('app.cover_search.not_a_picture_address');
  }
  try {
    final answer = await web.get(
      uri,
      maxBytes: LookupHttp.maxImage,
      redirects: 2,
    );
    if (answer.status != 200 ||
        !const [
          'jpg',
          'png',
          'webp',
          'gif',
        ].contains(imageKind(answer.bytes))) {
      throw no('app.cover_search.could_not_fetch');
    }
    return answer.bytes;
  } on LookupError catch (e) {
    throw no(
      e.failure == LookupFailure.tooLarge
          ? 'app.cover_search.over_10_mb'
          : 'app.cover_search.could_not_fetch',
    );
  }
}

/// Sends a cast this phone looked up to the server, to be merged by its own rule (it adds, and leaves alone what the
/// reader typed or deleted). Sent at once, or when the server answers. False when the server would not take it.
Future<bool> sendFoundCast(
  OfflineWrites writes,
  int serverId,
  List<FoundCast> cast, {
  String name = '',
}) async {
  if (cast.isEmpty) return true;
  try {
    final sent = await writes.write(
      'POST',
      '/metadata/reverify/apply',
      {
        'items': [
          ApplyItem(
            type: 'movie',
            id: serverId,
            set: {
              'cast': [for (final c in cast) c.toJson()],
            },
          ).toJson(),
        ],
      },
      local: () async {},
      name: name,
    );
    final results = sent.answer is Map ? (sent.answer as Map)['results'] : null;
    return !sent.sent ||
        (results is List &&
            results.isNotEmpty &&
            results.first is Map &&
            (results.first as Map)['ok'] == true);
  } on ApiException {
    return false;
  }
}

/// Whether a cast for the work [serverId] is still waiting to be sent.
bool castIsWaiting(OfflineWrites writes, int serverId) => writes.hasPendingBody(
  '/metadata/reverify/apply',
  (body) =>
      body is Map &&
      body['items'] is List &&
      (body['items'] as List).any(
        (i) =>
            i is Map &&
            i['id'] == serverId &&
            i['set'] is Map &&
            (i['set'] as Map).containsKey('cast'),
      ),
);

/// The rows of a work only this phone had, as [sendFoundCast] takes them: what is sent once the work is on the server.
List<FoundCast> heldCast(Work w) => [
  for (final c in w.details.cast)
    FoundCast(
      character: c.character,
      actor: c.actor,
      image: c.actorImageUrl,
      characterImage: c.characterImageUrl,
    ),
];

/// [PairedWorkEdit] with the finding and linking of a source also done by this phone. Everything else is the server's,
/// so [available] stays "paired".
class FallbackWorkEdit implements WorkEditService, PhoneLooks {
  FallbackWorkEdit(this.server, this.checks, {this.writes});

  final PairedWorkEdit server;
  final PhoneChecks checks;
  final OfflineWrites? writes;
  final _turn = _Turn();

  PhoneLookups get phone => checks.lookups;

  @override
  bool get available => server.available;
  @override
  bool get foundByPhone => _turn.byPhone;
  @override
  String get warning => _turn.warning;

  @override
  Future<List<SourceCandidate>> findSources(Work work) =>
      _turn.call(server.available, () => server.findSources(work), () async {
        if (_book(work.kind)) {
          final hits = await phone.books(
            title: work.title,
            author: work.creator,
            isbn: work.details.isbn,
          );
          return [
            for (final h in hits)
              if (h.title.isNotEmpty && h.sourceId.isNotEmpty) _candidate(h),
          ];
        }
        final found = await _screenSearch(
          phone,
          work.kind,
          work.title,
          work.year ?? 0,
        );
        _turn.warning = found.warning;
        return [
          for (final h in found.hits)
            if (h.title.isNotEmpty && h.sourceId.isNotEmpty)
              SourceCandidate(
                source: h.source,
                sourceId: h.sourceId,
                title: h.title,
                year: h.year > 0 ? h.year : null,
                cover: h.poster,
                mediaType: h.mediaType,
                tmdbId: h.tmdbId,
              ),
        ];
      });

  static SourceCandidate _candidate(BookHit h) => SourceCandidate(
    source: h.source,
    sourceId: h.sourceId,
    title: h.title,
    creator: h.author,
    year: h.publishedYear > 0 ? h.publishedYear : null,
    cover: h.coverUrl,
    googleId: h.googleId,
    openLibraryId: h.openLibraryId,
  );

  @override
  Future<void> linkSource(Work work, SourceCandidate c) async {
    final book = _book(work.kind);
    if (work.serverId == null || !server.available) {
      return book ? _pin(work, c) : _pull(work, c);
    }
    try {
      await server.linkSource(work, c);
    } on ServerException catch (e) {
      if (!phoneShouldTry(e)) rethrow;
      // a book's link is only its ids, which this phone keeps and asks by
      if (book) return _pin(work, c);
      if (e.unanswered) return _pullAndTell(work, c);
      // the server answers and could not fetch: it is given what this phone fetched
      final r = await _record(c);
      await server.setRecord(work, {
        if (r.title.isNotEmpty) 'title': r.title,
        'director': r.director,
        'release_year': r.year,
        // as the web applies a match: with a new year or into one with none, and never one the reader decided
        if (r.monthDay.isNotEmpty &&
            !work.monthDayMine &&
            (r.year != work.year || work.monthDay.isEmpty))
          'release_md': r.monthDay,
        'description': r.overview,
        'genres': genreNames(r.genres),
        'series': r.series,
        'publisher': r.publisher,
        if (r.tmdbId > 0) 'tmdb_id': r.tmdbId,
        if (r.tvdbId > 0) 'tvdb_id': r.tvdbId,
        if (r.igdbId > 0) 'igdb_id': r.igdbId,
        if (r.poster.isNotEmpty) 'poster_url': r.poster,
      });
      await _write(work, r);
      await _sendCast(work, r.cast);
    }
  }

  Future<void> _pin(Work work, SourceCandidate c) =>
      checks.store.setWorkDetails(
        work.id,
        work.details.copyWith(
          lookupIds: {
            ...work.details.lookupIds,
            if (c.googleId.isNotEmpty) 'google': c.googleId,
            if (c.openLibraryId.isNotEmpty) 'openlibrary': c.openLibraryId,
            c.source: c.sourceId,
          },
        ),
      );

  /// The id the server is sent: TheTVDB's and the others' own, TMDB's number where the candidate has it.
  static String _id(SourceCandidate c) =>
      c.source != 'tvdb' && c.tmdbId > 0 ? '${c.tmdbId}' : c.sourceId;

  Future<FilmRecord> _record(SourceCandidate c) =>
      phone.record(c.source, _id(c), show: c.mediaType == 'show');

  Future<void> _pull(Work work, SourceCandidate c) async =>
      _write(work, await _record(c));

  /// The phone's copy now, and the server told to pull the same record when it answers again.
  Future<void> _pullAndTell(Work work, SourceCandidate c) async {
    final record = await _record(c);
    final w = writes;
    if (w == null) return _write(work, record);
    try {
      await w.write(
        'PUT',
        '${workRoute(realmOfKind(work.kind))}/${work.serverId}',
        {
          'source': c.source,
          'source_id': _id(c),
          'media_type': mediaTypeOf(work.kind),
        },
        local: () => _write(work, record),
        name: work.title,
      );
    } on ApiException {
      throw ServerException(tx('app.lookup.offline'));
    }
  }

  /// A film's or show's record from its source, written over the phone's copy as the server writes it over its own.
  Future<void> _write(Work work, FilmRecord r) async {
    final store = checks.store;
    await store.updateWork(
      work.id,
      WorkDraft(
        title: r.title.isEmpty ? work.title : r.title,
        kind: work.kind,
        creator: r.director,
        year: r.year,
        yearCirca: r.year == (work.year ?? 0) && work.yearCirca,
        // ones already there in that year stay, and ones the reader decided are not filled again
        monthDay:
            work.monthDayMine ||
                (r.year == work.year && work.monthDay.isNotEmpty)
            ? (r.year == work.year ? work.monthDay : '')
            : r.monthDay,
        language: work.language,
      ),
    );
    final d = work.details;
    await store.setWorkDetails(
      work.id,
      d.copyWith(
        description: r.overview,
        genres: genreNames(r.genres),
        series: joinSeries(r.series, splitSeries(d.series).$2),
        publisher: r.publisher,
        lookupIds: {
          ...d.lookupIds,
          if (r.tmdbId > 0) 'tmdb': '${r.tmdbId}',
          if (r.tvdbId > 0) 'tvdb': '${r.tvdbId}',
          if (r.igdbId > 0) 'igdb': '${r.igdbId}',
          if (r.source == 'wikidata') 'wikidata': r.sourceId,
        },
        fetchedAt: DateTime.now(),
      ),
    );
    if (r.poster.isNotEmpty) await checks.keepCover(work.id, r.poster);
    await checks.keepCast(work.id, r.cast);
  }

  Future<void> _sendCast(Work work, List<FoundCast> cast) async {
    final id = work.serverId, w = writes;
    if (id == null || w == null || !server.available) return;
    if (!await sendFoundCast(w, id, cast, name: work.title)) {
      _turn.warning = tx('app.lookup.cast_not_sent');
    }
  }

  /// A cast asked of the server, or, when it cannot, read by this phone, kept here and sent to it.
  Future<void> _castFrom(
    Work work,
    Future<void> Function() ask,
    Future<List<FoundCast>> Function() find,
  ) => _turn.call(work.serverId != null && server.available, ask, () async {
    final cast = await find();
    await checks.keepCast(work.id, cast);
    await _sendCast(work, cast);
  });

  @override
  Future<void> fetchCastFromTvdb(Work work, {int? tvdbId}) => _castFrom(
    work,
    () => server.fetchCastFromTvdb(work, tvdbId: tvdbId),
    () async {
      // as the server does: the work's own id wins, and one given is kept for a work with none
      final held = int.tryParse(work.details.lookupIds['tvdb'] ?? '') ?? 0;
      final id = held > 0 ? held : tvdbId ?? 0;
      if (id <= 0) throw NeedsTvdbId(tx('error.lookup.no-tvdb-id'));
      final record = await phone.record(
        'tvdb',
        '$id',
        show: work.kind == WorkKind.show,
      );
      if (held <= 0) await _pinTvdb(work.id, id);
      return record.cast;
    },
  );

  Future<void> _pinTvdb(int workId, int tvdb) async {
    final w = await checks.store.work(workId);
    if (w == null) return;
    await checks.store.setWorkDetails(
      w.id,
      w.details.copyWith(lookupIds: {...w.details.lookupIds, 'tvdb': '$tvdb'}),
    );
  }

  @override
  Future<void> fetchCastFromImdb(Work work, String imdb) =>
      _castFrom(work, () => server.fetchCastFromImdb(work, imdb), () async {
        final id = imdbTitleId(imdb);
        if (id.isEmpty) throw LookupProblem(tx('app.lookup.imdb_bad_link'));
        final List<FoundCast>? cast;
        try {
          cast = await imdbCast(phone.web, id);
        } on LookupError catch (e) {
          throw LookupProblem(
            tx(
              e.unreached ? 'app.lookup.offline' : 'app.lookup.source_failed',
              {'source': 'IMDb'},
            ),
          );
        }
        return cast ?? (throw LookupProblem(tx('app.lookup.imdb_no_title')));
      });
  @override
  Future<void> addCast(
    Work work, {
    required String character,
    String actor = '',
  }) => server.addCast(work, character: character, actor: actor);
  @override
  Future<void> editCast(
    int castId, {
    required String character,
    String actor = '',
  }) => server.editCast(castId, character: character, actor: actor);
  @override
  Future<void> removeCast(int castId) => server.removeCast(castId);
  @override
  Future<Map<String, Object?>> record(Work work) => server.record(work);

  /// Whether a cover for [work] is this phone's alone to keep: the server has not got the work, or there is none.
  bool _here(Work work) => work.serverId == null || !server.available;

  @override
  Future<String> setCoverFromLink(Work work, String url) async {
    final covers = checks.covers;
    if (!_here(work) || covers == null) {
      return server.setCoverFromLink(work, url);
    }
    final bytes = await fetchTypedPicture(phone.web, url);
    return covers.keepLocal(bytes, 'link.${imageKind(bytes)}');
  }

  @override
  Future<void> clearCover(Work work) async {
    // taking the name off the phone's copy, which the screen does, is all there is to it here
    if (!_here(work)) await server.clearCover(work);
  }

  @override
  Future<void> setFavorite(Work work, bool on) => server.setFavorite(work, on);
  @override
  Future<bool> setRatings(Work work, {int? book, int? audio}) =>
      server.setRatings(work, book: book, audio: audio);
  @override
  Future<void> addRead(
    Work work, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
    String format = 'text',
  }) => server.addRead(
    work,
    startedAt: startedAt,
    finishedAt: finishedAt,
    outcome: outcome,
    format: format,
  );
  @override
  Future<void> updateRead(
    int readId, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
  }) => server.updateRead(
    readId,
    startedAt: startedAt,
    finishedAt: finishedAt,
    outcome: outcome,
  );
  @override
  Future<void> deleteRead(int readId) => server.deleteRead(readId);
  @override
  Future<void> saveDetails(Work work, WorkDetailsEdit edit) =>
      server.saveDetails(work, edit);
  @override
  Future<void> setSeries(Work work, String name, double index) =>
      server.setSeries(work, name, index);
  @override
  Future<void> removeCastActor(int castId) => server.removeCastActor(castId);
}

class FallbackMetadataService implements MetadataService, PhoneLooks {
  FallbackMetadataService(this.server, this.checks, {this.writes});

  final MetadataService server;
  final PhoneChecks checks;
  final OfflineWrites? writes;
  final _list = _Turn();

  /// 'type:id' of an item this phone checked, and the phone's id of its work.
  final _mine = <String, int>{};
  bool _byPhone = false;

  /// How many works the last fill or cover fetch done by this phone changed.
  int changed = 0;

  @override
  bool get available => true;
  @override
  bool get foundByPhone => _byPhone;
  @override
  String get warning => '';

  /// Whether there is no server at all, so the whole of this screen is the phone's.
  bool get phoneOnly => !server.available;

  /// Whether the works listed are this phone's own (no server, or none to be had), so nothing here is the server's.
  bool get listedByPhone => _list.byPhone;

  @override
  Future<List<GapWork>> works() =>
      _list.call(server.available, server.works, _phoneWorks);

  Future<List<GapWork>> _phoneWorks() async {
    final store = checks.store;
    final quotes = await store.quoteCounts();
    final all = await store.works();
    return [
      for (final w in all)
        GapWork(
          kind: _book(w.kind) ? 'book' : 'movie',
          id: w.id,
          title: w.title,
          creator: w.creator,
          cover: w.cover,
          lowRes: await _small(w.cover),
          gaps: _gaps(w),
          quotes: quotes[w.id] ?? 0,
          mediaType: _book(w.kind) ? '' : mediaTypeOf(w.kind),
          local: true,
        ),
    ];
  }

  Future<bool> _small(String cover) async {
    if (cover.isEmpty) return false;
    final width = await checks.covers?.widthOfKept(cover) ?? 0;
    return width > 0 && width < lowResCoverWidth;
  }

  static List<String> _gaps(Work w) {
    final d = w.details;
    final book = _book(w.kind);
    bool has(String source) => (d.lookupIds[source] ?? '').isNotEmpty;
    return [
      if (w.cover.isEmpty)
        tx(book ? 'common.field.cover.label' : 'common.field.poster.label'),
      if (w.creator.isEmpty)
        tx(book ? 'common.field.author.label' : 'common.field.director.label'),
      if (d.series.isEmpty) tx('common.field.series.label'),
      if (w.year == null) tx('common.field.year.label'),
      if (!book && d.cast.isEmpty) tx('common.field.cast.label'),
      if (d.genres.isEmpty) tx('movies.group.genre.label'),
      if (d.description.isEmpty) tx('common.field.description.label'),
      if (book
          ? d.isbn.isEmpty && !has('google') && !has('openlibrary')
          : !has('tmdb') && !has('tvdb') && !has('igdb'))
        tx('app.metadata.source'),
    ];
  }

  @override
  Future<List<List<DuplicateWork>>> duplicates() async {
    if (!server.available) return const [];
    try {
      return await server.duplicates();
    } on ServerException catch (e) {
      if (!phoneShouldTry(e)) rethrow;
      return const [];
    }
  }

  @override
  Future<void> merge({
    required bool book,
    required int into,
    required List<int> from,
  }) => server.merge(book: book, into: into, from: from);

  static String _key(String type, int id) => '$type:$id';

  /// The phone's works that [works] are: its own id for one it listed, the server's for the rest.
  Future<Map<GapWork, Work>> _held(List<GapWork> works) async {
    final all = await checks.store.works();
    final out = <GapWork, Work>{};
    for (final g in works) {
      final w = all.where(
        (w) =>
            _book(w.kind) == g.isBook &&
            (g.local ? w.id == g.id : w.serverId == g.id),
      );
      if (w.isNotEmpty) out[g] = w.first;
    }
    return out;
  }

  Future<ReverifyItem> _phoneCheck(GapWork g, Work w) async {
    final item = await checks.check(w, id: g.id);
    _mine[_key(item.type, item.id)] = w.id;
    _byPhone = true;
    return item;
  }

  @override
  Future<List<ReverifyItem>> check(
    List<GapWork> works, {
    bool offers = false,
  }) async {
    _byPhone = false;
    _mine.clear();
    final held = await _held(works);
    final theirs = [
      for (final g in works)
        if (!g.local) g,
    ];
    final out = <ReverifyItem>[];
    ServerException? failure;
    if (theirs.isNotEmpty) {
      var answered = <ReverifyItem>[];
      if (server.available) {
        try {
          answered = await server.check(theirs, offers: offers);
        } on ServerException catch (e) {
          if (!phoneShouldTry(e)) rethrow;
          failure = e;
        }
      }
      for (final g in theirs) {
        final said = answered.where((i) => i.id == g.id && i.type == g.kind);
        final w = held[g];
        if (said.isNotEmpty && said.first.status != 'fetch_failed') {
          out.add(said.first);
        } else if (w != null) {
          final mine = await _phoneCheck(g, w);
          // the server's own answer stands where the phone does no better
          if (said.isNotEmpty && !mine.checked) {
            _mine.remove(_key(mine.type, mine.id));
            out.add(said.first);
          } else {
            out.add(mine);
          }
        } else if (said.isNotEmpty) {
          out.add(said.first);
        }
      }
    }
    for (final g in works) {
      final w = held[g];
      if (g.local && w != null) out.add(await _phoneCheck(g, w));
    }
    if (out.isEmpty && failure != null) throw failure;
    return out;
  }

  @override
  Future<List<ApplyResult>> apply(List<ApplyItem> items) async {
    final theirs = <ApplyItem>[];
    final out = <ApplyResult>[];
    for (final item in items) {
      final local = _mine[_key(item.type, item.id)];
      if (local == null) {
        theirs.add(item);
        continue;
      }
      final w = await checks.store.work(local);
      if (w == null) continue;
      out.add(await _write(w, item));
    }
    if (theirs.isNotEmpty) out.addAll(await server.apply(theirs));
    return out;
  }

  /// A phone-checked change: to the phone's copy for a work only it has; to the server (at once, or when it answers,
  /// with the phone's copy changed now) for one the server has too.
  Future<ApplyResult> _write(Work w, ApplyItem item) async {
    final q = writes;
    if (w.serverId == null || !server.available || q == null) {
      return checks.apply(w, item);
    }
    ApplyResult? mine;
    try {
      final sent = await q.write(
        'POST',
        '/metadata/reverify/apply',
        {
          'items': [
            // a cast is added to, so the server is not asked to agree about what the phone saw there
            ApplyItem(
              type: item.type,
              id: item.id,
              set: item.set,
              sources: item.sources,
              expect: {...item.expect}..remove('cast'),
            ).toJson(),
          ],
        },
        local: () async => mine = await checks.apply(w, item),
        name: w.title,
      );
      if (!sent.sent) return mine!;
      final results = sent.answer is Map
          ? (sent.answer as Map)['results']
          : null;
      final r = results is List && results.isNotEmpty ? results.first : null;
      return ApplyResult(
        type: item.type,
        id: item.id,
        ok: r is Map && r['ok'] == true,
        error: r is Map ? '${r['error'] ?? ''}' : '',
        note: r is Map ? '${r['note'] ?? ''}' : '',
      );
    } on ApiException catch (e) {
      throw ServerException(
        e.detail.isNotEmpty
            ? e.detail
            : tx('app.admin_service.the_server_could_not_do_that'),
      );
    }
  }

  /// Checks each work and writes the changes [keep] lets through.
  Future<void> _phoneJob(
    bool Function(Work w) wanted,
    bool Function(FieldDiff d) keep,
  ) async {
    _byPhone = true;
    changed = 0;
    final listed = await _phoneWorks();
    final held = await _held(listed);
    var offline = 0, asked = 0;
    String why = '';
    for (final g in listed) {
      final w = held[g];
      if (w == null || !wanted(w)) continue;
      asked++;
      final item = await _phoneCheck(g, w);
      if (item.status == 'fetch_failed') {
        offline++;
        why = item.error;
        // nothing answers: the rest are not asked one by one
        if (offline >= 3 && offline == asked) break;
        continue;
      }
      final set = {
        for (final d in item.diffs)
          if (keep(d)) d.field: d.fresh,
      };
      if (set.isEmpty) continue;
      final said = await _write(
        w,
        ApplyItem(
          type: item.type,
          id: item.id,
          set: set,
          expect: {
            for (final d in item.diffs)
              if (keep(d)) d.field: d.stored,
          },
        ),
      );
      if (said.ok) changed++;
    }
    if (asked > 0 && offline == asked) throw ServerException(why);
  }

  static bool _empty(Object? v) =>
      v == null || v == '' || v == 0 || (v is List && v.isEmpty);

  @override
  Future<void> fillAll() async {
    if (server.available) {
      try {
        _byPhone = false;
        return await server.fillAll();
      } on ServerException catch (e) {
        if (!phoneShouldTry(e)) rethrow;
      }
    }
    // only what is empty, and never a title
    await _phoneJob(
      (w) => _gaps(w).isNotEmpty,
      (d) => d.field != 'title' && _empty(d.stored),
    );
  }

  @override
  Future<void> fetchCovers({bool missingOnly = true}) async {
    if (server.available) {
      try {
        _byPhone = false;
        return await server.fetchCovers(missingOnly: missingOnly);
      } on ServerException catch (e) {
        if (!phoneShouldTry(e)) rethrow;
      }
    }
    await _phoneJob(
      (w) => !missingOnly || w.cover.isEmpty,
      (d) => d.field == 'cover' || d.field == 'poster',
    );
  }
}
