/// A check of one work against the sources, done by the phone: what the server's re-verify does
/// (internal/httpapi/reverify_handlers.go) over the phone's own copy, and the writing of what the reader accepts.
library;

import 'dart:typed_data';

import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../text/partial_date.dart';
import '../metadata/metadata_service.dart';
import '../sync/fingerprint.dart';
import 'books.dart';
import 'casts.dart';
import 'films.dart';
import 'isbn.dart';
import 'lookup_http.dart';
import 'lookups.dart';
import 'pictures.dart';
import 'text.dart';
import 'wikis.dart';

/// Where the phone keeps a cover it fetched itself.
abstract interface class LocalCovers {
  /// Keeps [bytes] ('jpg', 'png', 'webp' or 'gif') and returns the name a work's cover is stored under.
  Future<String> keepLocal(Uint8List bytes, String fileName);

  /// How wide the kept picture [name] is; 0 when that cannot be told.
  Future<int> widthOfKept(String name);
}

bool isScreenKind(WorkKind k) => realmOfKind(k) == Realm.screen;

/// The server's word for the kind of a film, show or game.
String mediaTypeOf(WorkKind k) => switch (k) {
  WorkKind.show => 'show',
  WorkKind.game => 'game',
  _ => 'movie',
};

final _numbered = RegExp(r'^(.*\S)\s+#(\d+(?:\.\d+)?)$');

/// "Arsène Lupin #4" into the name and the place ([joinSeries] the other way).
(String, double) splitSeries(String s) {
  final m = _numbered.firstMatch(s.trim());
  return m == null ? (s.trim(), 0) : (m[1]!, double.parse(m[2]!));
}

/// What the phone holds of [w], under the server's field names.
Map<String, Object?> storedFields(Work w) {
  final d = w.details;
  final (series, at) = splitSeries(d.series);
  int id(String source) => int.tryParse(d.lookupIds[source] ?? '') ?? 0;
  return {
    'title': w.title,
    'description': d.description,
    'genres': d.genres,
    'series': series,
    'series_index': at,
    if (isScreenKind(w.kind)) ...{
      'cast': [
        for (final c in d.cast) {'character': c.character, 'actor': c.actor},
      ],
      'director': w.creator,
      'release_year': w.year ?? 0,
      'release_md': PartialDate.workDate(w.year, w.monthDay),
      'poster': w.cover,
      'tmdb_id': id('tmdb'),
      'tvdb_id': id('tvdb'),
      'igdb_id': id('igdb'),
    } else ...{
      'author': w.creator,
      'published_year': w.year ?? 0,
      'published_md': PartialDate.workDate(w.year, w.monthDay),
      'isbn': d.isbn,
      'subtitle': d.subtitle,
      'publisher': d.publisher,
      'pages': d.pages,
      'cover': w.cover,
    },
  };
}

/// Offers a supplier's month and day as a field of its own whose value is the whole date: only where the work has
/// none, or the supplier's year is another one (the server's dateDiff).
void _dateDiff(
  List<FieldDiff> diffs,
  String field,
  Work w,
  int year,
  String md,
) {
  if (md.isEmpty || year == 0) return;
  if (year == w.year && w.monthDay.isNotEmpty) return;
  diffs.add(
    FieldDiff(
      field: field,
      stored: PartialDate.workDate(w.year, w.monthDay),
      fresh: PartialDate.workDate(year, md),
      yours: w.monthDayMine,
    ),
  );
}

/// Covers narrower than this are offered a better one.
const lowResCoverWidth = 500;

class PhoneChecks {
  PhoneChecks(this.lookups, this.store, this.covers, {this.faces});

  final PhoneLookups lookups;
  final LibraryStore store;
  final LocalCovers? covers;

  /// Told the character pictures a cast brought, so a chip and a character's page draw them.
  final void Function(Map<String, String> faces)? faces;

  /// Adds [found] to the cast this phone holds for work [workId], with its pictures. How many credits are new.
  Future<int> keepCast(int workId, List<FoundCast> found) async {
    final before = await store.work(workId);
    if (before == null || found.isEmpty) return 0;
    var rows = addCast(before.details.cast, found);
    final added = rows.length - before.details.cast.length;
    final c = covers;
    if (c != null) {
      rows = await fetchCastPictures(lookups.web, rows, c.keepLocal);
    }
    // read again: pictures take a while, and the work may have changed meanwhile
    final work = await store.work(workId);
    if (work == null) return 0;
    await store.setWorkDetails(work.id, work.details.copyWith(cast: rows));
    faces?.call({
      for (final r in rows)
        if (r.characterImage.isNotEmpty) r.character: r.characterImage,
    });
    return added;
  }

  Future<bool> _wantsPicture(String stored) async =>
      stored.isEmpty ||
      (await covers?.widthOfKept(stored) ?? lowResCoverWidth) <
          lowResCoverWidth;

  /// Looks [w] up again and says what differs from what the phone holds. Nothing is written. [id] is what the item
  /// is known by to the caller.
  Future<ReverifyItem> check(Work w, {required int id}) async {
    await lookups.ready();
    final screen = isScreenKind(w.kind);
    ReverifyItem item(
      String status, {
      String source = '',
      String error = '',
      List<FieldDiff> diffs = const [],
      bool needsKey = false,
    }) => ReverifyItem(
      type: screen ? 'movie' : 'book',
      id: id,
      title: w.title,
      status: status,
      source: source,
      error: error,
      diffs: diffs,
      needsKey: needsKey,
    );
    try {
      return screen ? await _screen(w, item) : await _book(w, item);
    } on LookupProblem catch (e) {
      return item('fetch_failed', error: e.message, needsKey: e.needsKey);
    } on LookupError catch (e) {
      return item(
        'fetch_failed',
        error: tx(
          e.unreached
              ? 'app.lookup.offline'
              : (e.failure == LookupFailure.quota
                    ? 'app.lookup.books_quota'
                    : 'error.lookup.retry'),
        ),
      );
    }
  }

  Future<ReverifyItem> _book(
    Work w,
    ReverifyItem Function(
      String, {
      String source,
      String error,
      List<FieldDiff> diffs,
      bool needsKey,
    })
    item,
  ) async {
    final st = storedFields(w);
    final isbn = normalizeIsbn(w.details.isbn);
    final googleId = w.details.lookupIds['google'] ?? '';
    final BookHit? c;
    if (isbn.isNotEmpty) {
      c = (await lookups.books(isbn: isbn)).firstOrNull;
    } else if (googleId.isNotEmpty) {
      c = await googleVolume(
        lookups.web,
        googleId,
        lookups.key('google_books_key'),
      );
    } else {
      return item('unpinned', error: tx('reverify.why.book-unpinned'));
    }
    if (c == null) return item('fetch_failed', error: tx('reverify.why.gone'));
    final diffs = <FieldDiff>[];
    void add(String field, Object? fresh) {
      final other = c!.sources[field];
      diffs.add(
        FieldDiff(
          field: field,
          stored: st[field],
          fresh: fresh,
          source: other != null && other != c.source ? other : '',
        ),
      );
    }

    void text(String field, String fresh) {
      final f = fresh.trim();
      if (f.isNotEmpty && f != st[field]) add(field, f);
    }

    text('title', c.title);
    text('author', c.author);
    text('description', c.description);
    if (c.publishedYear != 0 && c.publishedYear != st['published_year']) {
      add('published_year', c.publishedYear);
    }
    _dateDiff(diffs, 'published_md', w, c.publishedYear, c.publishedMd);
    if (c.genres.isNotEmpty) {
      final fresh = cappedGenres(c.genres);
      if (!sameGenreSet(w.details.genres, fresh)) add('genres', fresh);
    }
    text('series', c.series);
    if (c.seriesIndex != 0 && c.seriesIndex != st['series_index']) {
      add('series_index', c.seriesIndex);
    }
    if (c.isbn13.isNotEmpty && c.isbn13 != isbn) add('isbn', c.isbn13);
    text('subtitle', c.subtitle);
    text('publisher', c.publisher);
    if (c.pages != 0 && c.pages != w.details.pages) add('pages', c.pages);
    if (c.coverUrl.isNotEmpty && await _wantsPicture(w.cover)) {
      add('cover', c.coverUrl);
    }
    return item('ok', source: c.source, diffs: diffs);
  }

  /// The one game IGDB calls exactly this, or why there is not one.
  Future<(String, String)> _gameByTitle(Work w) async {
    final want = gameTitleKey(w.title);
    final year = w.year ?? 0;
    final hits = [
      for (final c in await lookups.igdb!.search(w.title, year))
        if (gameTitleKey(c.title) == want &&
            (year == 0 || c.year == 0 || c.year == year))
          c,
    ];
    if (hits.isEmpty) return ('', tx('reverify.why.game-none'));
    if (hits.length > 1) return ('', tx('reverify.why.game-several'));
    final id = hits.single.sourceId;
    for (final other in await store.works(kind: WorkKind.game)) {
      if (other.id != w.id && other.details.lookupIds['igdb'] == id) {
        return ('', tx('reverify.why.game-taken', {'title': other.title}));
      }
    }
    return (id, '');
  }

  Future<ReverifyItem> _screen(
    Work w,
    ReverifyItem Function(
      String, {
      String source,
      String error,
      List<FieldDiff> diffs,
      bool needsKey,
    })
    item,
  ) async {
    final st = storedFields(w);
    final ids = w.details.lookupIds;
    final show = w.kind == WorkKind.show;
    final game = w.kind == WorkKind.game;
    final tvdbId = ids['tvdb'] ?? '', tmdbId = ids['tmdb'] ?? '';
    var igdbId = ids['igdb'] ?? '';
    if (game && igdbId.isEmpty && tmdbId.isEmpty && tvdbId.isEmpty) {
      if (lookups.igdb == null) {
        return item(
          'unpinned',
          error: tx('app.lookup.why_game_key'),
          needsKey: true,
        );
      }
      final (found, why) = await _gameByTitle(w);
      if (found.isEmpty) return item('unpinned', error: why);
      igdbId = found;
    }

    final fetched = <FilmRecord>[];
    LookupError? failed;
    Future<void> add(Future<FilmRecord?> Function() ask) async {
      try {
        final d = await ask();
        if (d != null) fetched.add(d);
      } on LookupError catch (e) {
        failed = e;
      }
    }

    final tvdb = lookups.tvdb, tmdb = lookups.tmdb, igdb = lookups.igdb;
    if (tvdbId.isNotEmpty && tvdb != null) {
      await add(() => tvdb.details(tvdbId, show: show));
    }
    if (tmdbId.isNotEmpty && tmdb != null) {
      await add(() => tmdb.details(int.tryParse(tmdbId) ?? 0, show: show));
    }
    if (igdbId.isNotEmpty && igdb != null) {
      await add(() => igdb.details(igdbId));
    }
    if (fetched.isEmpty) {
      final e = failed;
      if (e != null) {
        return item(
          'fetch_failed',
          error: tx(e.unreached ? 'app.lookup.offline' : 'error.lookup.retry'),
        );
      }
      if (game && igdbId.isNotEmpty && igdb == null) {
        return item(
          'fetch_failed',
          error: tx('app.lookup.why_game_key'),
          needsKey: true,
        );
      }
      if ('$tmdbId$tvdbId$igdbId'.isNotEmpty) {
        return item(
          'fetch_failed',
          error: tx('app.lookup.why_pinned_key'),
          needsKey: true,
        );
      }
      return item('unpinned', error: tx('reverify.why.unpinned'));
    }

    // the keyless sources, asked once a database has answered
    final title = w.title.trim();
    if (title.isNotEmpty) {
      final web = lookups.web;
      if (w.kind == WorkKind.film) {
        await add(() => letterboxdDetails(web, title));
      }
      await add(() async {
        final wiki = await fandomFindWiki(
          web,
          title,
          splitSeries(w.details.series).$1,
        );
        return wiki.isEmpty ? null : fandomWorkDetails(web, title, wiki);
      });
      await add(
        () =>
            wikipediaWorkDetails(web, title, mediaTypeOf(w.kind), w.year ?? 0),
      );
    }

    final first = fetched.first;
    final diffs = <FieldDiff>[];
    void add1(String field, Object? fresh, [String source = '']) => diffs.add(
      FieldDiff(field: field, stored: st[field], fresh: fresh, source: source),
    );
    void text(String field, String fresh) {
      final f = fresh.trim();
      if (f.isNotEmpty && f != st[field]) add1(field, f);
    }

    text('title', first.title);
    text('director', first.director);
    text('description', first.overview);
    if (first.year != 0 && first.year != st['release_year']) {
      add1('release_year', first.year);
    }
    _dateDiff(diffs, 'release_md', w, first.year, first.monthDay);
    if (first.genres.isNotEmpty) {
      final fresh = cappedGenres(first.genres);
      if (!sameGenreSet(w.details.genres, fresh)) add1('genres', fresh);
    }
    text('series', first.series);
    var cast = [
      for (final f in fetched)
        if (f.cast.isNotEmpty) f.cast,
    ].firstOrNull;
    if (cast == null && game) {
      // a wiki's character list is often the only one a game has
      final wiki = fetched.where((f) => f.source == 'fandom').firstOrNull;
      if (wiki != null) {
        final listed = await fandomCharacters(lookups.web, wiki.sourceId);
        if (listed.isNotEmpty) cast = listed;
      }
    }
    if (cast != null &&
        addCast(w.details.cast, cast).length > w.details.cast.length) {
      add1('cast', [for (final c in cast) c.toJson()]);
    }
    final picture = await _wantsPicture(w.cover);
    if (first.poster.isNotEmpty && picture) add1('poster', first.poster);
    for (final (field, fresh) in [
      ('tmdb_id', first.tmdbId),
      ('tvdb_id', first.tvdbId),
      ('igdb_id', first.igdbId),
    ]) {
      if (fresh != 0 && fresh != st[field]) add1(field, fresh);
    }
    // a wiki fills a description or a picture the phone has none of
    bool has(String field) => diffs.any((d) => d.field == field);
    for (final f in fetched) {
      if (f.source != 'fandom' && f.source != 'wikipedia') continue;
      if (w.details.description.trim().isEmpty &&
          !has('description') &&
          f.overview.trim().isNotEmpty) {
        add1('description', f.overview.trim(), f.source);
      }
      if (w.cover.isEmpty && !has('poster') && f.poster.trim().isNotEmpty) {
        add1('poster', f.poster.trim(), f.source);
      }
    }
    return item(
      'ok',
      source: first.source,
      diffs: fetched.length > 1 ? _withAlts(diffs, fetched) : diffs,
    );
  }

  /// Where more than one source answered a field, each answer, for the reader to choose.
  List<FieldDiff> _withAlts(List<FieldDiff> diffs, List<FilmRecord> fetched) {
    Object? of(String field, FilmRecord d) => switch (field) {
      'title' => d.title,
      'director' => d.director,
      'description' => d.overview,
      'release_year' => d.year == 0 ? '' : d.year,
      'series' => d.series,
      'genres' => d.genres.isEmpty ? '' : cappedGenres(d.genres),
      'poster' => d.poster,
      _ => '',
    };
    return [
      for (final diff in diffs)
        () {
          final alts = [
            for (final f in fetched)
              if (of(diff.field, f) case final v when v != null && v != '')
                FieldAlt(f.source, v),
          ];
          return alts.length < 2
              ? diff
              : FieldDiff(
                  field: diff.field,
                  stored: diff.stored,
                  fresh: diff.fresh,
                  source: diff.source,
                  alts: alts,
                );
        }(),
    ];
  }

  /// Writes what the reader accepted into the phone's library. A field that no longer holds what they were shown is
  /// left alone.
  Future<ApplyResult> apply(Work w, ApplyItem item) async {
    ApplyResult said(bool ok, [String note = '']) => ApplyResult(
      type: item.type,
      id: item.id,
      ok: ok,
      note: note,
      error: ok ? '' : note,
    );
    final work = await store.work(w.id);
    if (work == null) return said(false, tx('reverify.why.gone'));
    final now = storedFields(work);
    bool same(Object? a, Object? b) {
      if (a is List && b is List) {
        return a.length == b.length &&
            [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);
      }
      return a == b;
    }

    final set = {
      for (final e in item.set.entries)
        // a cast is only added to, so it needs no agreement about what was there
        if (e.key == 'cast' ||
            !item.expect.containsKey(e.key) ||
            same(item.expect[e.key], now[e.key]))
          e.key: e.value,
    };
    String text(String field) => '${set[field] ?? now[field] ?? ''}'.trim();
    int number(String field) {
      final v = set[field] ?? now[field];
      return v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    }

    final screen = isScreenKind(work.kind);
    final creator = screen ? 'director' : 'author';
    final year = screen ? 'release_year' : 'published_year';
    // the month and day are written only beside their own year, and never over ones already there
    final offered = PartialDate.read(
      '${set[screen ? 'release_md' : 'published_md'] ?? ''}',
    );
    String? monthDay;
    var dateLeft = '';
    if (offered != null) {
      final kept = number(year) == (work.year ?? 0) ? work.monthDay : '';
      if (offered.signedYear == number(year) && kept.isEmpty) {
        monthDay = offered.monthDay;
      } else {
        dateLeft = tx('app.server.note_month_day');
      }
    }
    if (set.containsKey('title') ||
        set.containsKey(creator) ||
        set.containsKey(year) ||
        monthDay != null) {
      await store.updateWork(
        work.id,
        WorkDraft(
          title: text('title').isEmpty ? work.title : text('title'),
          kind: work.kind,
          creator: text(creator),
          year: number(year),
          yearCirca: set.containsKey(year) ? false : work.yearCirca,
          language: work.language,
          monthDay: monthDay,
          // the reader ticked it: it is no longer the one they set or cleared
          monthDayMine: monthDay == null ? null : false,
        ),
      );
    }
    final d = work.details;
    final genres = set['genres'];
    final at = set['series_index'] ?? now['series_index'];
    await store.setWorkDetails(
      work.id,
      d.copyWith(
        description: set.containsKey('description')
            ? text('description')
            : null,
        genres: genres is List ? [for (final g in genres) '$g'] : null,
        series: set.containsKey('series') || set.containsKey('series_index')
            ? joinSeries(text('series'), at)
            : null,
        isbn: set.containsKey('isbn') ? text('isbn') : null,
        subtitle: set.containsKey('subtitle') ? text('subtitle') : null,
        publisher: set.containsKey('publisher') ? text('publisher') : null,
        pages: set.containsKey('pages') ? number('pages') : null,
        lookupIds: {
          ...d.lookupIds,
          for (final source in const ['tmdb', 'tvdb', 'igdb'])
            if (set.containsKey('${source}_id'))
              source: '${number('${source}_id')}',
        },
        fetchedAt: DateTime.now(),
      ),
    );
    final cast = set['cast'];
    if (cast is List) {
      await keepCast(work.id, [for (final c in cast) FoundCast.fromJson(c)]);
    }
    final picture = set[screen ? 'poster' : 'cover'];
    if (picture is String && picture.isNotEmpty) {
      if (!await keepCover(work.id, picture)) {
        return said(
          true,
          [
            if (dateLeft.isNotEmpty) dateLeft,
            tx('app.cover_search.could_not_fetch'),
          ].join('; '),
        );
      }
    }
    return said(true, dateLeft);
  }

  /// Fetches the picture at [url] and makes it the work's cover on this phone.
  Future<bool> keepCover(int workId, String url) async {
    final c = covers;
    if (c == null) return false;
    final got = await fetchCatalogueImage(lookups.web, url);
    // a drawing (svg) is not a cover the phone keeps
    if (got == null || got.$2 == 'svg') return false;
    await store.setWorkCover(workId, await c.keepLocal(got.$1, 'c.${got.$2}'));
    return true;
  }
}
