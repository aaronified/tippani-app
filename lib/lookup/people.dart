/// A person, studio or publisher looked up by this phone, as the server's fetch does it (internal/metadata/people.go,
/// internal/httpapi/portrait_handlers.go and people_handlers.go): which source answers for which role, namesakes told
/// apart by the reader's own books, and the reference pages.
library;

import '../l10n/l10n.dart';
import 'casts.dart' show commonsFileUrl;
import 'lookup_http.dart';
import 'lookups.dart';
import 'text.dart';

class FoundPerson {
  const FoundPerson({
    this.bio = '',
    this.born = '',
    this.died = '',
    this.links = const {},
    this.portrait = '',
    this.signature = '',
  });

  final String bio, born, died;

  /// Provider to address.
  final Map<String, String> links;

  /// Addresses of the pictures.
  final String portrait, signature;

  bool get isEmpty =>
      bio.isEmpty &&
      born.isEmpty &&
      died.isEmpty &&
      links.isEmpty &&
      portrait.isEmpty &&
      signature.isEmpty;
}

String _str(Object? v) => v is String ? v.trim() : '';
int _num(Object? v) => v is num ? v.toInt() : 0;
Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};
List<Map<Object?, Object?>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) x.cast<Object?, Object?>(),
];

final _fourDigits = RegExp(r'[0-9]{4}');
String _year(String s) => _fourDigits.firstMatch(s)?.group(0) ?? s.trim();

const _openLibrary = 'https://openlibrary.org';
const _wikidata = 'https://www.wikidata.org';

Future<Map<Object?, Object?>> _ask(LookupHttp web, String url) async {
  final answer = await web.get(Uri.parse(url));
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  return _map(answer.json);
}

/// [_ask] for a step the lookup can do without: nothing where it fails.
Future<Map<Object?, Object?>> _try(LookupHttp web, String url) async {
  try {
    return await _ask(web, url);
  } on LookupError {
    return const {};
  }
}

String _query(Map<String, String> q) => Uri(queryParameters: q).query;

/// The English Wikipedia article a Wikidata item has, '' for none.
Future<String> _wikipediaOf(LookupHttp web, String qid) async {
  if (!qid.startsWith('Q')) return '';
  final body = await _try(
    web,
    '$_wikidata/wiki/Special:EntityData/${Uri.encodeComponent(qid)}.json',
  );
  final title = _str(
    _map(
      _map(_map(_map(body['entities'])[qid])['sitelinks'])['enwiki'],
    )['title'],
  );
  return title.isEmpty
      ? ''
      : 'https://en.wikipedia.org/wiki/${Uri.encodeComponent(title.replaceAll(' ', '_'))}';
}

/// The values of a Wikidata item's [property].
Future<List<Map<Object?, Object?>>> _claims(
  LookupHttp web,
  String qid,
  String property,
) async {
  final body = await _try(
    web,
    '$_wikidata/w/api.php?${_query({'action': 'wbgetclaims', 'property': property, 'entity': qid, 'format': 'json'})}',
  );
  return _maps(_map(body['claims'])[property]);
}

Object? _value(Map<Object?, Object?> statement) =>
    _map(_map(statement['mainsnak'])['datavalue'])['value'];

/// The file an item's picture property names, served resized by Commons.
Future<String> _file(LookupHttp web, String qid, String property) async {
  if (!qid.startsWith('Q')) return '';
  final found = await _claims(web, qid, property);
  return found.isEmpty ? '' : commonsFileUrl(_str(_value(found.first)));
}

/// The lead picture of a Wikipedia article.
Future<String> _leadImage(LookupHttp web, String page) async {
  final u = Uri.tryParse(page.trim());
  if (u == null ||
      u.scheme != 'https' ||
      !(u.host == 'wikipedia.org' || u.host.endsWith('.wikipedia.org')) ||
      !u.path.startsWith('/wiki/')) {
    return '';
  }
  final body = await _try(
    web,
    'https://${u.host}/w/api.php?${_query({'action': 'query', 'prop': 'pageimages', 'piprop': 'original', 'titles': Uri.decodeComponent(u.path.substring(6)), 'format': 'json', 'formatversion': '2', 'redirects': '1'})}',
  );
  return _str(
    _map(
      _maps(_map(body['query'])['pages']).firstOrNull?['original'],
    )['source'],
  );
}

/// The author Open Library pins [name] to: the only one of that exact name (or, where nobody has it, the only one
/// found), else the one who wrote one of [titles]; '' where that does not say which. Nobody is taken for having
/// written the most (ADR-0164).
Future<String> _authorKey(
  LookupHttp web,
  String name,
  List<String> titles,
) async {
  final body = await _ask(
    web,
    '$_openLibrary/search/authors.json?${_query({'q': name, 'limit': '10'})}',
  );
  final found = [
    for (final d in _maps(body['docs']))
      if (_str(d['key']).isNotEmpty)
        (
          key: _str(d['key']).replaceFirst('/authors/', ''),
          name: _str(d['name']),
        ),
  ];
  if (found.isEmpty) return '';
  final wanted = name.trim().toLowerCase();
  final exact = [
    for (final c in found)
      if (c.name.toLowerCase() == wanted) c,
  ];
  final pool = exact.isEmpty ? found : exact;
  if (pool.length > 1) {
    final mine = {
      for (final t in titles)
        if (normalizeWork(t).isNotEmpty) normalizeWork(t),
    };
    for (final c in mine.isEmpty ? const [] : pool) {
      final works = await _try(
        web,
        '$_openLibrary/authors/${Uri.encodeComponent(c.key)}/works.json?limit=50',
      );
      if (_maps(works['entries'])
          .any((w) => mine.contains(normalizeWork(_str(w['title']))))) {
        return c.key;
      }
    }
  }
  return pool.length == 1 ? pool.single.key : '';
}

/// An author's Wikidata item found through one of their books, for a thin Open Library record: a bare name search
/// would as soon find a namesake.
Future<String> _itemByBook(
  LookupHttp web,
  String name,
  List<String> titles,
) async {
  final surname = normalizeWork(name.trim().split(RegExp(r'\s+')).last);
  for (final title in titles.take(2)) {
    final hits = await _try(
      web,
      '$_wikidata/w/api.php?${_query({'action': 'wbsearchentities', 'search': title, 'language': 'en', 'type': 'item', 'limit': '5', 'format': 'json'})}',
    );
    for (final hit in _maps(hits['search']).take(4)) {
      final by = await _claims(web, _str(hit['id']), 'P50');
      final author = by.isEmpty ? '' : _str(_map(_value(by.first))['id']);
      if (author.isEmpty) continue;
      final body = await _try(
        web,
        '$_wikidata/wiki/Special:EntityData/${Uri.encodeComponent(author)}.json',
      );
      final label = _str(
        _map(
          _map(_map(_map(body['entities'])[author])['labels'])['en'],
        )['value'],
      );
      if (surname.isNotEmpty && normalizeWork(label).contains(surname)) {
        return author;
      }
    }
  }
  return '';
}

/// An author, translator, editor or speaker, from Open Library and what it points at. [known] is the Open Library
/// id already settled on.
Future<FoundPerson> _author(
  LookupHttp web,
  String name,
  List<String> titles, [
  String known = '',
]) async {
  final key = known.isNotEmpty ? known : await _authorKey(web, name, titles);
  if (key.isEmpty) return const FoundPerson();
  final page = '$_openLibrary/authors/${Uri.encodeComponent(key)}';
  final a = await _try(web, '$page.json');
  final links = <String, String>{'openlibrary': page};
  var qid = _str(_map(a['remote_ids'])['wikidata']);
  var wikipedia = _str(a['wikipedia']);
  if (wikipedia.isEmpty) {
    wikipedia =
        [
          for (final l in _maps(a['links']))
            if (_str(l['url']).contains('wikipedia.org/wiki/')) _str(l['url']),
        ].firstOrNull ??
        '';
  }
  if (wikipedia.isNotEmpty) links['wikipedia'] = wikipedia;
  final photo = [
    if (a['photos'] is List)
      for (final p in a['photos'] as List)
        if (_num(p) > 0) _num(p),
  ].firstOrNull;
  var portrait = photo == null
      ? ''
      : 'https://covers.openlibrary.org/a/id/$photo-L.jpg';
  if (portrait.isEmpty) portrait = await _leadImage(web, wikipedia);
  if (qid.isNotEmpty) {
    if (wikipedia.isEmpty) {
      final found = await _wikipediaOf(web, qid);
      if (found.isNotEmpty) links['wikipedia'] = found;
    }
    if (portrait.isEmpty) portrait = await _file(web, qid, 'P18');
  } else {
    qid = await _itemByBook(web, name, titles);
    if (qid.isNotEmpty) {
      final found = await _wikipediaOf(web, qid);
      if (found.isNotEmpty) links['wikipedia'] = found;
      if (portrait.isEmpty) portrait = await _file(web, qid, 'P18');
    }
  }
  final bio = a['bio'];
  return FoundPerson(
    bio: _str(bio is Map ? bio['value'] : bio),
    born: _year(_str(a['birth_date'])),
    died: _year(_str(a['death_date'])),
    links: links,
    portrait: portrait,
    signature: await _file(web, qid, 'P109'),
  );
}

/// An actor or director, from TMDB's person search. [facts] false asks for the reference pages alone.
Future<FoundPerson> _tmdbPerson(
  LookupHttp web,
  String key,
  String name, {
  bool facts = true,
}) async {
  // a v4 token goes in the header; a v3 key is a query parameter
  final bearer = key.startsWith('ey');
  Future<Map<Object?, Object?>> ask(
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final answer = await web.get(
      Uri.parse('https://api.themoviedb.org/3$path')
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

  final hits = await ask('/search/person', {'query': name});
  final id = _num(_maps(hits['results']).firstOrNull?['id']);
  if (id == 0) return const FoundPerson();
  final links = <String, String>{
    'tmdb': 'https://www.themoviedb.org/person/$id',
  };
  try {
    final ids = await ask('/person/$id/external_ids');
    final imdb = _str(ids['imdb_id']);
    if (imdb.isNotEmpty) {
      links['imdb'] = 'https://www.imdb.com/name/${Uri.encodeComponent(imdb)}/';
    }
    if (_num(ids['tvdb_id']) != 0) {
      links['tvdb'] = 'https://thetvdb.com/people/${_num(ids['tvdb_id'])}';
    }
    final wikipedia = await _wikipediaOf(web, _str(ids['wikidata_id']));
    if (wikipedia.isNotEmpty) links['wikipedia'] = wikipedia;
  } on LookupError {
    // the person's own page is link enough
  }
  if (!facts) return FoundPerson(links: links);
  final p = await ask('/person/$id');
  final picture = _str(p['profile_path']);
  return FoundPerson(
    bio: _str(p['biography']),
    born: _year(_str(p['birthday'])),
    died: _year(_str(p['deathday'])),
    links: links,
    portrait: picture.isEmpty ? '' : 'https://image.tmdb.org/t/p/h632$picture',
  );
}

/// What a source's failure is told the reader as.
LookupProblem lookupProblemOf(LookupError e, String kind) {
  final source = sourceOfKind(kind);
  if (e.failure == LookupFailure.auth) {
    return LookupProblem(
      tx('app.lookup.key_rejected', {'source': source}),
      needsKey: true,
    );
  }
  return LookupProblem(
    e.unreached
        ? tx('app.lookup.offline')
        : tx('app.lookup.source_failed', {'source': source}),
  );
}

/// The source a role is mostly looked up in.
String sourceOfKind(String kind) => switch (kind) {
  'actor' || 'director' => 'TMDB',
  'studio' || 'publisher' => 'IGDB',
  _ => 'Open Library',
};

/// Looks [name] up as a [kind]. [titles] are the reader's books by them, which tell namesakes apart; [openLibrary] is
/// the author already settled on. A source that needs a key this phone has none of, or could not be reached, is a
/// [LookupProblem].
Future<FoundPerson> findPerson(
  PhoneLookups phone,
  String kind,
  String name, [
  List<String> titles = const [],
  String openLibrary = '',
]) async {
  await phone.ready();
  LookupProblem noKey(String source) => LookupProblem(
    tx('app.lookup.needs_key', {'source': source}),
    needsKey: true,
  );
  final source = sourceOfKind(kind);
  try {
    switch (kind) {
      case 'actor' || 'director':
        final tmdb = phone.tmdb ?? (throw noKey(source));
        return await _tmdbPerson(phone.web, tmdb.key, name);
      case 'studio' || 'publisher':
        // a company is not a person: IGDB, never an author search
        final igdb = phone.igdb ?? (throw noKey(source));
        final c = await igdb.company(name);
        return c == null
            ? const FoundPerson()
            : FoundPerson(links: c.links, portrait: c.logo);
      default:
        final found = await _author(phone.web, name, titles, openLibrary);
        final tmdb = phone.tmdb;
        // a speaker's pages are TMDB's to find where Open Library has none
        if (kind == 'speaker' && found.links.isEmpty && tmdb != null) {
          return await _tmdbPerson(phone.web, tmdb.key, name, facts: false);
        }
        return found;
    }
  } on LookupError catch (e) {
    throw lookupProblemOf(e, kind);
  }
}
