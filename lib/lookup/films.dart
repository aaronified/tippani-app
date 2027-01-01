/// TMDB and TheTVDB, asked as internal/metadata/tmdb.go and tvdb.go ask them.
library;

import 'dart:convert';

import '../text/partial_date.dart';
import 'casts.dart';
import 'lookup_http.dart';
import 'text.dart';

const maxFilmHits = 8;

/// One candidate of a film, show or game search (the server's MovieCandidate).
class FilmHit {
  const FilmHit({
    required this.source,
    required this.sourceId,
    required this.mediaType,
    required this.title,
    this.year = 0,
    this.monthDay = '',
    this.overview = '',
    this.poster = '',
    this.tmdbId = 0,
  });

  /// 'tmdb', 'tvdb', 'igdb' or 'wikidata'.
  final String source, sourceId;

  /// 'movie', 'show' or 'game'.
  final String mediaType;
  final String title;
  final int year;

  /// The month and day of [year], "", "MM" or "MM-DD", as far as the supplier gave them.
  final String monthDay;
  final String overview;

  /// A picture to show in a picker; '' when the hit has none.
  final String poster;
  final int tmdbId;
}

/// One supplier's full record of a work (the server's MovieDetails).
class FilmRecord {
  FilmRecord({
    required this.source,
    required this.sourceId,
    required this.mediaType,
    this.title = '',
    this.director = '',
    this.publisher = '',
    this.year = 0,
    this.monthDay = '',
    this.overview = '',
    this.genres = const [],
    this.series = '',
    this.poster = '',
    this.thumb = '',
    this.tmdbId = 0,
    this.tvdbId = 0,
    this.igdbId = 0,
    this.slug = '',
    this.cast = const [],
  });

  final String source, sourceId, mediaType;
  String title;

  /// The director of a film, the creator of a show, the studio of a game.
  String director;
  String publisher;
  int year;
  String monthDay;
  String overview;
  List<String> genres;
  String series;

  /// The full-size picture, and a small one for a picker.
  String poster, thumb;
  int tmdbId, tvdbId, igdbId;

  /// IGDB's short name for a game.
  String slug;

  /// Who is in it, as the source lists them; empty where it lists nobody.
  List<FoundCast> cast;

  FilmHit hit() => FilmHit(
    source: source,
    sourceId: sourceId,
    mediaType: mediaType,
    title: title,
    year: year,
    monthDay: monthDay,
    overview: overview,
    poster: thumb.isEmpty ? poster : thumb,
    tmdbId: tmdbId,
  );
}

String _str(Object? v) => v is String ? v : '';
int _num(Object? v) => v is num ? v.toInt() : 0;
Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};
List<Map<Object?, Object?>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) x.cast<Object?, Object?>(),
];
List<String> _names(Object? v) => [
  for (final x in _maps(v))
    if (_str(x['name']).isNotEmpty) _str(x['name']),
];

/// TMDB's date, month and day.
String _monthDay(String date) =>
    PartialDate.monthDayIn(date, leadingYear(date));

class Tmdb {
  const Tmdb(this.http, this.key);

  final LookupHttp http;
  final String key;

  static const _base = 'https://api.themoviedb.org/3';
  static const _thumb = 'https://image.tmdb.org/t/p/w342';
  static const _full = 'https://image.tmdb.org/t/p/original';

  Future<Map<Object?, Object?>> _get(
    String path,
    Map<String, String> query,
  ) async {
    // a v4 token goes in the header; a v3 key is a query parameter
    final bearer = key.startsWith('ey');
    final answer = await http.get(
      Uri.parse('$_base$path')
          .replace(queryParameters: {...query, if (!bearer) 'api_key': key}),
      headers: {if (bearer) 'Authorization': 'Bearer $key'},
    );
    if (answer.status == 401) {
      throw const LookupError(LookupFailure.auth, status: 401);
    }
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    return _map(answer.json);
  }

  Future<List<FilmHit>> search(
    String title,
    int year, {
    bool show = false,
  }) async {
    final body = await _get('/search/${show ? 'tv' : 'movie'}', {
      'query': title,
      if (year > 0) (show ? 'first_air_date_year' : 'year'): '$year',
    });
    return [
      for (final m in _maps(body['results']).take(maxFilmHits))
        FilmHit(
          source: 'tmdb',
          sourceId: '${_num(m['id'])}',
          mediaType: show ? 'show' : 'movie',
          tmdbId: _num(m['id']),
          title: _str(m[show ? 'name' : 'title']),
          year: leadingYear(_str(m[show ? 'first_air_date' : 'release_date'])),
          monthDay: _monthDay(
            _str(m[show ? 'first_air_date' : 'release_date']),
          ),
          overview: _str(m['overview']),
          poster: _str(m['poster_path']).isEmpty
              ? ''
              : '$_thumb${_str(m['poster_path'])}',
        ),
    ];
  }

  Future<FilmRecord> details(int id, {bool show = false}) async {
    final r = await _get('/${show ? 'tv' : 'movie'}/$id', {
      'append_to_response': show
          ? 'aggregate_credits,external_ids'
          : 'credits,external_ids',
    });
    final path = _str(r['poster_path']);
    var director = '';
    if (show) {
      final made = _maps(r['created_by']);
      if (made.isNotEmpty) director = _str(made.first['name']);
    } else {
      for (final c in _maps(_map(r['credits'])['crew'])) {
        if (c['job'] == 'Director') {
          director = _str(c['name']);
          break;
        }
      }
    }
    return FilmRecord(
      source: 'tmdb',
      sourceId: '${_num(r['id'])}',
      mediaType: show ? 'show' : 'movie',
      tmdbId: _num(r['id']),
      title: _str(r[show ? 'name' : 'title']),
      overview: _str(r['overview']),
      year: leadingYear(_str(r[show ? 'first_air_date' : 'release_date'])),
      monthDay: _monthDay(_str(r[show ? 'first_air_date' : 'release_date'])),
      series: show ? '' : _str(_map(r['belongs_to_collection'])['name']),
      genres: _names(r['genres']),
      director: director,
      poster: path.isEmpty ? '' : '$_full$path',
      thumb: path.isEmpty ? '' : '$_thumb$path',
      cast: tmdbCast(r, show: show),
    );
  }
}

/// TheTVDB's v4 API: a login with the key (and the subscriber's PIN where there is one), then a bearer token.
class Tvdb {
  Tvdb(this.http, this.key, {this.pin = ''});

  final LookupHttp http;
  final String key, pin;
  String _token = '';

  static const _base = 'https://api4.thetvdb.com/v4';

  Future<void> _login() async {
    final answer = await http.post(
      Uri.parse('$_base/login'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'apikey': key,
        if (pin.trim().isNotEmpty) 'pin': pin.trim(),
      }),
    );
    if (answer.status == 401 || answer.status == 403) {
      throw LookupError(LookupFailure.auth, status: answer.status);
    }
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    _token = _str(_map(_map(answer.json)['data'])['token']);
    if (_token.isEmpty) throw const LookupError(LookupFailure.auth);
  }

  Future<Object?> _get(String path, [Map<String, String>? query]) async {
    if (_token.isEmpty) await _login();
    var url = Uri.parse('$_base$path');
    if (query != null) url = url.replace(queryParameters: query);
    Future<LookupAnswer> ask() =>
        http.get(url, headers: {'Authorization': 'Bearer $_token'});
    var answer = await ask();
    if (answer.status == 401) {
      // an expired token: sign in once more and ask again
      await _login();
      answer = await ask();
    }
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    return _map(answer.json)['data'];
  }

  Future<List<FilmHit>> search(
    String title,
    int year, {
    bool show = false,
  }) async {
    final data = await _get('/search', {
      'query': title,
      'type': show ? 'series' : 'movie',
      if (year > 0) 'year': '$year',
    });
    return [
      for (final m in _maps(
        data,
      ).where((m) => _str(m['tvdb_id']).isNotEmpty).take(maxFilmHits))
        FilmHit(
          source: 'tvdb',
          sourceId: _str(m['tvdb_id']),
          mediaType: _str(m['type']).toLowerCase() == 'series'
              ? 'show'
              : 'movie',
          title: _str(m['name']),
          year: int.tryParse(_str(m['year']).trim()) ?? 0,
          overview: _str(m['overview']),
          poster: _str(m['image_url']),
        ),
    ];
  }

  Future<FilmRecord> details(String id, {bool show = false}) async {
    final r = _map(
      await _get(
        '/${show ? 'series' : 'movies'}/${Uri.encodeComponent(id)}/extended',
      ),
    );
    var director = '';
    for (final c in _maps(r['characters'])) {
      final type = c['peopleType'];
      if ((type == 'Director' || type == 'Creator') && director.isEmpty) {
        director = _str(c['personName']);
      }
    }
    final year = int.tryParse(_str(r['year']).trim()) ?? 0;
    return FilmRecord(
      source: 'tvdb',
      sourceId: id,
      mediaType: show ? 'show' : 'movie',
      tvdbId: _num(r['id']),
      title: _str(r['name']),
      overview: _str(r['overview']),
      year: year != 0 ? year : leadingYear(_str(r['firstAired'])),
      // only where the first airing is in the year kept: monthDayIn asks
      monthDay: PartialDate.monthDayIn(
        _str(r['firstAired']),
        year != 0 ? year : leadingYear(_str(r['firstAired'])),
      ),
      poster: _str(r['image']),
      thumb: _str(r['image']),
      genres: _names(r['genres']),
      director: director,
      cast: tvdbCast(r['characters']),
    );
  }
}
