/// IGDB and Wikidata's games, asked as internal/metadata/igdb.go and wikidata_games.go ask them.
library;

import '../text/partial_date.dart';
import 'films.dart';
import 'lookup_http.dart';
import 'text.dart';

String _str(Object? v) => v is String ? v : '';
int _num(Object? v) => v is num ? v.toInt() : 0;
Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};
List<Map<Object?, Object?>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) x.cast<Object?, Object?>(),
];

const _igdbImages = 'https://images.igdb.com/igdb/image/upload';

String igdbCoverUrl(String imageId) =>
    imageId.isEmpty ? '' : '$_igdbImages/t_cover_big_2x/$imageId.jpg';

String _igdbThumb(String imageId) =>
    imageId.isEmpty ? '' : '$_igdbImages/t_cover_small/$imageId.jpg';

int _igdbYear(Object? ts) {
  final s = _num(ts);
  return s <= 0
      ? 0
      : DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true).year;
}

/// The month and day of an IGDB game's first release, to the precision that release date's own format states. The
/// timestamp alone says nothing: a game of which only the year is known has a whole one too.
String _igdbMonthDay(Map<Object?, Object?> g) {
  final first = _num(g['first_release_date']);
  var md = '';
  for (final rd in _maps(g['release_dates'])) {
    if (first <= 0 || _num(rd['date']) != first) continue;
    final at = DateTime.fromMillisecondsSinceEpoch(first * 1000, isUtc: true);
    final full = PartialDate(at.year, month: at.month, day: at.day).monthDay;
    md = PartialDate.fuller(md, switch (_str(
      _map(rd['date_format'])['format'],
    )) {
      'YYYYMMMMDD' => full,
      'YYYYMMMM' => full.substring(0, 2),
      _ => '',
    });
  }
  return md;
}

/// A quoted Apicalypse string.
String _quoted(String s) =>
    '"${s.trim().replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll(RegExp(r'[\r\n]'), ' ')}"';

/// IGDB: a Twitch client-credentials token, then queries posted as text.
class Igdb {
  Igdb(this.http, this.clientId, this.secret);

  final LookupHttp http;
  final String clientId, secret;
  String _token = '';
  DateTime? _until;

  Future<void> _authenticate([bool patient = false]) async {
    final answer = await http.post(
      Uri.parse('https://id.twitch.tv/oauth2/token'),
      headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
      body: Uri(
        queryParameters: {
          'client_id': clientId,
          'client_secret': secret,
          'grant_type': 'client_credentials',
        },
      ).query,
      patient: patient,
    );
    if (const {400, 401, 403}.contains(answer.status)) {
      throw LookupError(LookupFailure.auth, status: answer.status);
    }
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    final r = _map(answer.json);
    _token = _str(r['access_token']);
    if (_token.isEmpty) throw const LookupError(LookupFailure.auth);
    final life = _num(r['expires_in']);
    _until = life > 0 ? DateTime.now().add(Duration(seconds: life - 60)) : null;
  }

  Future<List<Map<Object?, Object?>>> _query(
    String apicalypse, [
    String endpoint = 'games',
    bool patient = false,
  ]) async {
    if (_token.isEmpty || (_until != null && DateTime.now().isAfter(_until!))) {
      await _authenticate(patient);
    }
    Future<LookupAnswer> ask() => http.post(
      Uri.parse('https://api.igdb.com/v4/$endpoint'),
      headers: {
        'Content-Type': 'text/plain',
        'Authorization': 'Bearer $_token',
        'Client-ID': clientId,
      },
      body: apicalypse,
      patient: patient,
    );
    var answer = await ask();
    if (answer.status == 401) {
      await _authenticate(patient);
      answer = await ask();
    }
    if (answer.status == 401 || answer.status == 403) {
      throw LookupError(LookupFailure.auth, status: answer.status);
    }
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    return _maps(answer.json);
  }

  Future<List<FilmHit>> search(String title, int year) async {
    final games = await _query(
      'search ${_quoted(title)}; fields name,slug,summary,first_release_date,cover.image_id; limit ${maxFilmHits * 2};',
    );
    return [
      for (final g
          in games
              .where((g) {
                if (_num(g['id']) == 0 || _str(g['name']).isEmpty) return false;
                final y = _igdbYear(g['first_release_date']);
                return !(year > 0 && y != 0 && y != year);
              })
              .take(maxFilmHits))
        FilmHit(
          source: 'igdb',
          sourceId: '${_num(g['id'])}',
          mediaType: 'game',
          title: _str(g['name']),
          year: _igdbYear(g['first_release_date']),
          overview: _str(g['summary']).trim(),
          poster: _igdbThumb(_str(_map(g['cover'])['image_id'])),
        ),
    ];
  }

  /// Companies as IGDB describes them, for [apicalypse] (everybody of a name, or one by id), with their games.
  Future<List<Map<Object?, Object?>>> companies(String apicalypse) => _query(
    '$apicalypse fields id,name,url,logo.image_id,websites.category,websites.url,'
        'start_date,description,developed.name,published.name;',
    'companies',
    true,
  );

  /// [name] as an Apicalypse string.
  static String quoted(String name) => _quoted(name);

  /// A studio's or publisher's pages and logo, from the company IGDB calls exactly [name]: its search ranks rather
  /// than filters, and a near miss would be another company's logo. Null when there is none.
  Future<({Map<String, String> links, String logo})?> company(
    String name,
  ) async {
    if (name.trim().isEmpty) return null;
    final found = await _query(
      'search ${_quoted(name)}; fields id,name,url,logo.image_id,websites.category,websites.url; limit 5;',
      'companies',
    );
    for (final c in found) {
      if (_str(c['name']).trim().toLowerCase() != name.trim().toLowerCase()) {
        continue;
      }
      final links = <String, String>{
        if (_str(c['url']).isNotEmpty) 'igdb': _str(c['url']),
      };
      // 1 is the company's own site and 4 is Wikipedia; the rest are shops and social accounts
      for (final w in _maps(c['websites'])) {
        final slot = switch (_num(w['category'])) {
          1 => 'official',
          4 => 'wikipedia',
          _ => '',
        };
        if (slot.isNotEmpty && _str(w['url']).isNotEmpty) {
          links.putIfAbsent(slot, () => _str(w['url']));
        }
      }
      return (
        links: links,
        logo: igdbCoverUrl(_str(_map(c['logo'])['image_id'])),
      );
    }
    return null;
  }

  Future<FilmRecord> details(String id) async {
    final n = int.tryParse(id.trim()) ?? 0;
    if (n <= 0) throw const LookupError(LookupFailure.unreadable);
    final games = await _query(
      'fields name,slug,summary,first_release_date,cover.image_id,genres.name,'
      'release_dates.date,release_dates.date_format.format,'
      'collection.name,franchises.name,involved_companies.developer,involved_companies.publisher,'
      'involved_companies.company.name,involved_companies.company.logo.image_id; where id = $n; limit 1;',
    );
    if (games.isEmpty) {
      throw const LookupError(LookupFailure.status, status: 404);
    }
    final g = games.first;
    var anyDev = '', soleDev = '', publisher = '';
    for (final c in _maps(g['involved_companies'])) {
      final name = _str(_map(c['company'])['name']);
      if (name.isEmpty) continue;
      if (c['developer'] == true) {
        if (anyDev.isEmpty) anyDev = name;
        if (c['publisher'] != true && soleDev.isEmpty) soleDev = name;
      }
      if (c['publisher'] == true && publisher.isEmpty) publisher = name;
    }
    var series = _str(_map(g['collection'])['name']);
    final franchises = _maps(g['franchises']);
    if (series.isEmpty && franchises.isNotEmpty) {
      series = _str(franchises.first['name']);
    }
    final cover = _str(_map(g['cover'])['image_id']);
    return FilmRecord(
      source: 'igdb',
      sourceId: '${_num(g['id'])}',
      mediaType: 'game',
      igdbId: _num(g['id']),
      slug: _str(g['slug']),
      title: _str(g['name']),
      overview: _str(g['summary']).trim(),
      year: _igdbYear(g['first_release_date']),
      monthDay: _igdbMonthDay(g),
      poster: igdbCoverUrl(cover),
      thumb: _igdbThumb(cover),
      genres: [
        for (final x in _maps(g['genres']))
          if (_str(x['name']).isNotEmpty) _str(x['name']),
      ],
      series: series,
      director: soleDev.isNotEmpty ? soleDev : anyDev,
      publisher: publisher,
    );
  }
}

/// Wikidata's games: keyless, the fallback the server falls back to.
class WikidataGames {
  const WikidataGames(this.http);

  final LookupHttp http;

  static const _game = 'Q7889';

  Future<Map<Object?, Object?>> _api(Map<String, String> query) async {
    final answer = await http.get(
      Uri.parse('https://www.wikidata.org/w/api.php')
          .replace(queryParameters: {...query, 'format': 'json'}),
    );
    if (answer.status != 200) {
      throw LookupError(LookupFailure.status, status: answer.status);
    }
    return _map(answer.json);
  }

  Future<Map<String, Map<Object?, Object?>>> _entities(
    List<String> ids,
    Map<String, String> what,
  ) async {
    final out = <String, Map<Object?, Object?>>{};
    for (var i = 0; i < ids.length; i += 50) {
      final r = await _api({
        'action': 'wbgetentities',
        'ids': ids
            .sublist(i, i + 50 > ids.length ? ids.length : i + 50)
            .join('|'),
        ...what,
      });
      _map(r['entities']).forEach((k, v) => out['$k'] = _map(v));
    }
    return out;
  }

  Future<Map<String, String>> _labels(List<String> ids) async {
    final all = await _entities(ids.toSet().toList(), const {
      'props': 'labels|claims',
      'languages': 'en',
    });
    return {
      for (final e in all.entries)
        if (_str(_map(_map(e.value['labels'])['en'])['value']).trim()
            case final l when l.isNotEmpty)
          e.key: l,
    };
  }

  static Iterable<Object?> _values(Map<Object?, Object?> claims, String p) => [
    for (final st in _maps(claims[p]))
      _map(_map(st['mainsnak'])['datavalue'])['value'],
  ];

  static List<String> _refs(Map<Object?, Object?> claims, String p) => [
    for (final v in _values(claims, p))
      if (_str(_map(v)['id']).isNotEmpty) _str(_map(v)['id']),
  ];

  /// The month and day of the earliest P577 date in [year], to the precision Wikidata states: 11 is a day, 10 a
  /// month, anything coarser neither.
  static String _monthDay(Map<Object?, Object?> claims, int year) {
    var best = '';
    var bestAt = '99-99';
    for (final v in _values(claims, 'P577')) {
      final precision = _num(_map(v)['precision']);
      if (precision < 10) continue;
      var t = _str(_map(v)['time']);
      if (t.startsWith('+')) t = t.substring(1);
      var md = PartialDate.monthDayIn(t, year);
      if (precision == 10 && md.length > 2) md = md.substring(0, 2);
      if (md.isEmpty) continue;
      // a month alone sorts after the days in it, so a day in the same month wins
      final at = md.length == 2 ? '$md-99' : md;
      if (at.compareTo(bestAt) < 0) {
        best = md;
        bestAt = at;
      }
    }
    return best;
  }

  /// The earliest publication date's year.
  static int _year(Map<Object?, Object?> claims) {
    var best = 0;
    for (final v in _values(claims, 'P577')) {
      var t = _str(_map(v)['time']);
      if (t.startsWith('+')) t = t.substring(1);
      final y = leadingYear(t);
      if (y > 0 && (best == 0 || y < best)) best = y;
    }
    return best;
  }

  static String _text(Map<Object?, Object?> claims, String p) {
    for (final v in _values(claims, p)) {
      if (_str(v).trim().isNotEmpty) return _str(v).trim();
    }
    return '';
  }

  static String _image(Map<Object?, Object?> claims) {
    final file = _text(claims, 'P18');
    return file.isEmpty
        ? ''
        : 'https://commons.wikimedia.org/wiki/Special:FilePath/${Uri.encodeComponent(file)}?width=600';
  }

  Future<List<FilmHit>> search(String title, int year) async {
    final t = title.trim();
    if (t.isEmpty) return const [];
    final found = await _api({
      'action': 'query',
      'list': 'search',
      'srsearch': 'haswbstatement:P31=$_game $t',
      'srlimit': '${maxFilmHits * 2}',
    });
    final hits = <(String, String)>[
      for (final h in _maps(_map(found['query'])['search']))
        if (_str(h['title']).startsWith('Q'))
          (_str(h['title']), stripHtml(_str(h['snippet']))),
    ];
    if (hits.isEmpty) return const [];
    final ids = [for (final h in hits) h.$1];
    final labels = await _labels(ids);
    final claims = await _entities(ids, const {'props': 'claims'});
    final out = <FilmHit>[];
    for (final (qid, about) in hits) {
      final label = labels[qid];
      if (label == null) continue;
      final c = _map(claims[qid]?['claims']);
      if (!_refs(c, 'P31').contains(_game)) continue;
      final y = _year(c);
      if (year > 0 && y != 0 && y != year) continue;
      out.add(
        FilmHit(
          source: 'wikidata',
          sourceId: qid,
          mediaType: 'game',
          title: label,
          year: y,
          monthDay: _monthDay(c, y),
          overview: about.trim(),
          poster: _image(c),
        ),
      );
      if (out.length == maxFilmHits) break;
    }
    return out;
  }

  /// The record of one item; null when Wikidata has none under [qid].
  Future<FilmRecord?> details(String qid) async {
    if (!qid.startsWith('Q')) return null;
    final all = await _entities([qid], const {'props': 'claims'});
    final c = _map(all[qid]?['claims']);
    if (c.isEmpty) return null;
    final developers = _refs(c, 'P178'), publishers = _refs(c, 'P123');
    var labels = <String, String>{};
    try {
      labels = await _labels([
        ...developers,
        ...publishers,
        ..._refs(c, 'P136'),
        ..._refs(c, 'P179'),
        qid,
      ]);
    } on LookupError {
      // the record without its names still has its year and picture
    }
    String first(List<String> ids) => ids
        .map((id) => labels[id] ?? '')
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    // a developer that did not also publish is the studio
    final own = first([
      for (final d in developers)
        if (!publishers.contains(d)) d,
    ]);
    final poster = _image(c);
    final genres = [
      for (final id in _refs(c, 'P136'))
        if (labels[id] != null) labels[id]!,
    ];
    return FilmRecord(
      source: 'wikidata',
      sourceId: qid,
      mediaType: 'game',
      slug: _text(c, 'P5794'),
      title: labels[qid] ?? '',
      director: own.isNotEmpty ? own : first(developers),
      publisher: first(publishers),
      year: _year(c),
      monthDay: _monthDay(c, _year(c)),
      genres: genres.length > 5 ? genres.sublist(0, 5) : genres,
      series: first(_refs(c, 'P179')),
      poster: poster,
      thumb: poster,
    );
  }
}
