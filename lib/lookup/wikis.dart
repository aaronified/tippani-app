/// The keyless suppliers a check asks after the databases: Letterboxd, the work's Fandom wiki and Wikipedia
/// (internal/metadata/letterboxd.go, fandom_details.go, wiki_lookup.go).
library;

import 'dart:convert';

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

/// A film's page at letterboxd.com is named for its title.
String letterboxdSlug(String title) => title
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{Nd}]+', unicode: true), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

final _ldJson = RegExp(
  r'<script type="application/ld\+json">(.*?)</script>',
  dotAll: true,
);
final _ldComment = RegExp(r'/\*.*?\*/', dotAll: true);
final _lbYear = RegExp(r'/films/year/(\d{4})/');

/// The structured record a Letterboxd film page carries; null when the page has no film.
FilmRecord? parseLetterboxd(String page, String slug) {
  final m = _ldJson.firstMatch(page);
  if (m == null) throw const LookupError(LookupFailure.unreadable);
  final Object? decoded;
  try {
    decoded = jsonDecode(m[1]!.replaceAll(_ldComment, '').trim());
  } on FormatException {
    throw const LookupError(LookupFailure.unreadable);
  }
  final ld = _map(decoded);
  if (_str(ld['name']).trim().isEmpty) {
    throw const LookupError(LookupFailure.unreadable);
  }
  var year = leadingYear(_str(ld['dateCreated']));
  if (year == 0) year = int.tryParse(_lbYear.firstMatch(page)?[1] ?? '') ?? 0;
  final poster = _str(ld['image']).trim();
  final companies = _maps(ld['productionCompany']);
  return FilmRecord(
    source: 'letterboxd',
    sourceId: slug,
    mediaType: 'movie',
    title: _str(ld['name']).trim(),
    overview: _str(ld['description']).trim(),
    poster: poster,
    thumb: poster,
    genres: [
      for (final g in ld['genre'] is List ? ld['genre'] as List : const [])
        if (g is String) g,
    ],
    director: [
      for (final d in _maps(ld['director']))
        if (_str(d['name']).trim().isNotEmpty) _str(d['name']).trim(),
    ].join(', '),
    publisher: companies.isEmpty ? '' : _str(companies.first['name']).trim(),
    year: year,
    monthDay: PartialDate.monthDayIn(_str(ld['dateCreated']), year),
  );
}

Future<FilmRecord?> letterboxdDetails(LookupHttp http, String title) async {
  final slug = letterboxdSlug(title);
  if (slug.isEmpty) return null;
  final answer = await http.get(
    Uri.parse('https://letterboxd.com/film/${Uri.encodeComponent(slug)}/'),
    headers: const {
      'User-Agent': LookupHttp.browserAgent,
      'Accept-Language': 'en-US,en;q=0.9',
    },
    maxBytes: LookupHttp.maxPage,
    cut: true,
  );
  if (answer.status == 404) return null;
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  return parseLetterboxd(answer.text, slug);
}

/// A title as a wiki's host name has it: no leading article, letters and digits only.
String fandomSlug(String title) {
  var t = title.trim().toLowerCase();
  for (final a in const ['the ', 'a ', 'an ']) {
    if (t.startsWith(a)) t = t.substring(a.length);
  }
  return t.replaceAll(RegExp(r'[^\p{L}\p{Nd}]', unicode: true), '');
}

final _romanTail = RegExp(
  r'(i|ii|iii|iv|v|vi|vii|viii|ix|x|xi|xii|xiii)$',
  caseSensitive: false,
);

/// The wikis to try for a work, best first: the title, shorter forms of it, then its series a word at a time.
List<String> fandomCandidates(String title, [String series = '']) {
  final out = <String>[];
  void add(String s) {
    if (s.isNotEmpty && !out.contains(s)) out.add(s);
  }

  final t = title.trim();
  if (t.isNotEmpty) {
    add(fandomSlug(t));
    var base = t;
    final cut = base.indexOf(RegExp('[:—–-]'));
    if (cut > 0) base = base.substring(0, cut).trim();
    add(fandomSlug(base));
    final trimmed = fandomSlug(base).replaceAll(RegExp(r'[0-9]+$'), '');
    add(trimmed);
    add(trimmed.replaceFirst(_romanTail, ''));
  }
  final words = series.trim().split(RegExp(r'\s+'));
  for (final s in [
    fandomSlug(series),
    for (var n = 1; n < words.length; n++)
      fandomSlug(words.sublist(0, n).join(' ')),
  ]) {
    if (out.length < 8) add(s);
  }
  return out;
}

String _wikiHost(String slug) => 'https://$slug.fandom.com';

/// The work's wiki, found by probing [fandomCandidates] and then asking Fandom's own index; '' when there is none.
Future<String> fandomFindWiki(
  LookupHttp http,
  String title, [
  String series = '',
]) async {
  var reached = false;
  LookupError? failure;
  for (final slug in fandomCandidates(title, series)) {
    try {
      final answer = await http.get(
        Uri.parse(
          '${_wikiHost(slug)}/api.php?action=query&meta=siteinfo&format=json',
        ),
      );
      if (answer.status == 200) return slug;
      if (answer.status == 404) reached = true;
    } on LookupError {
      continue;
    }
  }
  for (final term in [series.trim(), title.trim()]) {
    if (term.isEmpty) continue;
    try {
      final answer = await http.get(
        Uri.parse('https://community.fandom.com/api/v1/SearchSuggestions/List')
            .replace(queryParameters: {'query': term, 'limit': '1'}),
      );
      if (answer.status != 200) {
        failure = LookupError(LookupFailure.status, status: answer.status);
        continue;
      }
      reached = true;
      final items = _maps(_map(answer.json)['items']);
      if (items.isEmpty) continue;
      final host = Uri.tryParse(_str(items.first['url']).trim())?.host ?? '';
      if (!host.endsWith('.fandom.com')) continue;
      final slug = host.substring(0, host.length - '.fandom.com'.length);
      if (slug.isNotEmpty && slug != 'community' && !slug.contains('.')) {
        return slug;
      }
    } on LookupError catch (e) {
      failure = e;
    }
  }
  if (!reached && failure != null) throw failure;
  return '';
}

/// The wiki's article about the work: its introduction and its picture.
Future<FilmRecord?> fandomWorkDetails(
  LookupHttp http,
  String title,
  String wiki,
) async {
  if (title.trim().isEmpty ||
      !RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$').hasMatch(wiki)) {
    return null;
  }
  final answer = await http.get(
    Uri.parse('${_wikiHost(wiki)}/api.php').replace(
      queryParameters: {
        'action': 'query',
        'prop': 'extracts|pageimages',
        'explaintext': '1',
        'exintro': '1',
        'piprop': 'original',
        'titles': title.trim(),
        'format': 'json',
        'formatversion': '2',
        'redirects': '1',
      },
    ),
  );
  if (answer.status == 404) return null;
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final pages = _maps(_map(_map(answer.json)['query'])['pages']);
  if (pages.isEmpty) return null;
  final p = pages.first;
  final overview = _str(p['extract']).trim();
  final poster = _str(_map(p['original'])['source']).trim();
  if (p['missing'] == true || (overview.isEmpty && poster.isEmpty)) {
    return null;
  }
  final found = _str(p['title']).trim();
  return FilmRecord(
    source: 'fandom',
    sourceId: wiki,
    mediaType: '',
    title: found.isEmpty ? title.trim() : found,
    overview: overview,
    poster: poster,
    thumb: poster,
  );
}

const _mediumWords = {
  'movie': ['film', 'movie', 'anime'],
  'show': ['series', 'tv', 'television', 'miniseries', 'anime', 'show'],
  'game': ['game', 'video'],
};
const _mediumHint = {
  'movie': 'film',
  'show': 'TV series',
  'game': 'video game',
};

/// Whether an article is about this work: the same name, and a bracket (if any) naming its year or its medium.
bool wikipediaWorkFits(
  String article,
  String work,
  String mediaType,
  int year,
) {
  final (main, qualifier) = splitTitleQualifier(article);
  final (want, _) = splitTitleQualifier(work);
  if (foldRole(main).isEmpty || foldRole(main) != foldRole(want)) return false;
  if (qualifier.isEmpty) return true;
  final q = foldRole(qualifier);
  if (year != 0 && q.contains('$year')) return true;
  for (final w in q.split(' ')) {
    if (_mediumWords[mediaType]?.contains(w) ?? false) {
      return year == 0 ||
          !RegExp(r'\b(1[0-9]{3}|20[0-9]{2})\b')
              .allMatches(q)
              .any((m) => m[0] != '$year');
    }
  }
  return false;
}

Future<FilmRecord?> wikipediaWorkDetails(
  LookupHttp http,
  String title,
  String mediaType,
  int year,
) async {
  final t = title.trim();
  if (t.isEmpty) return null;
  final hint = _mediumHint[mediaType];
  final answer = await http.get(
    Uri.parse('https://en.wikipedia.org/w/api.php').replace(
      queryParameters: {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': hint == null ? t : '$t $hint',
        'gsrnamespace': '0',
        'gsrlimit': '5',
        'prop': 'extracts|pageimages|pageprops|info',
        'exintro': '1',
        'explaintext': '1',
        'exlimit': 'max',
        'piprop': 'original',
        'pilimit': 'max',
        'ppprop': 'disambiguation',
        'inprop': 'url',
        'format': 'json',
        'formatversion': '2',
      },
    ),
  );
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final pages = _maps(_map(_map(answer.json)['query'])['pages'])
      .where((p) => p['missing'] != true && _str(p['title']).trim().isNotEmpty)
      .toList();
  // the search's own order
  pages.sort((a, b) => _num(a['index']) - _num(b['index']));
  for (final p in pages) {
    final name = _str(p['title']).trim();
    if (_map(p['pageprops']).containsKey('disambiguation') ||
        !wikipediaWorkFits(name, t, mediaType, year)) {
      continue;
    }
    var extract = _str(p['extract']).trim();
    if (extract.runes.length > 2000) {
      extract = '${String.fromCharCodes(extract.runes.take(1999)).trim()}…';
    }
    final image = _str(_map(p['original'])['source']).trim();
    if (extract.isEmpty && image.isEmpty) continue;
    return FilmRecord(
      source: 'wikipedia',
      sourceId: name,
      mediaType: mediaType,
      title: splitTitleQualifier(name).$1,
      overview: extract,
      poster: image,
      thumb: image,
    );
  }
  return null;
}
