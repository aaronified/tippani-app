/// Everybody a name may mean, asked for by this phone as the server asks (ADR-0164; its
/// internal/metadata/person_search.go): every source that can answer about the role, the same person found in two of
/// them counted once, and nobody ranked into being the answer. Choosing is the library's, or the reader's
/// (`phone_choices.dart`); this file only finds, describes and reads a pasted link.
///
/// Nothing here guesses that two records are one person. They are merged only where a source says so itself: a
/// Wikidata id that Open Library or TMDB carries, the Open Library and TMDB ids Wikidata carries, or the Wikipedia
/// article IGDB lists for a company.
library;

import 'casts.dart' show commonsFileUrl;
import 'games.dart' show Igdb, igdbCoverUrl;
import 'lookup_http.dart';
import 'lookups.dart';

/// How many people one source is asked to describe: each costs up to two more requests.
const maxPerSource = 12;

/// How many people one question offers, and how many of each one's works it lists.
const maxOptions = 8;
const maxOptionWorks = 5;

String _str(Object? v) => v is String ? v.trim() : '';
int _num(Object? v) => v is num ? v.toInt() : 0;
Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};
List<Map<Object?, Object?>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) x.cast<Object?, Object?>(),
];

// ---- names ----

const _latinFolds = {
  'a': 'àáâãäåāăąǎạả',
  'c': 'çćĉċč',
  'd': 'ďđḍ',
  'e': 'èéêëēĕėęěẹẻẽếềểễệ',
  'g': 'ĝğġģǧ',
  'h': 'ĥħḥ',
  'i': 'ìíîïĩīĭįıǐịỉ',
  'j': 'ĵ',
  'k': 'ķḳ',
  'l': 'ĺļľŀłḷ',
  'm': 'ṁṃ',
  'n': 'ñńņňṅṇ',
  'o': 'òóôõöøōŏőơǒọỏốồổỗộớờởỡợ',
  'r': 'ŕŗřṛṝ',
  's': 'śŝşšșṣ',
  't': 'ţťŧțṭ',
  'u': 'ùúûüũūŭůűųưǔụủứừửữự',
  'w': 'ŵ',
  'y': 'ýÿŷỳỵỷỹ',
  'z': 'źżžẓ',
  'ss': 'ß',
  'ae': 'æ',
  'oe': 'œ',
  'th': 'þ',
};

final Map<int, String> _folds = {
  for (final e in _latinFolds.entries)
    for (final r in e.value.runes) r: e.key,
};

final _nameRune = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);

/// A name reduced to what two spellings of one name share: case, diacritics, punctuation and spacing all go, so
/// "J.K. Rowling" and "J. K. Rowling" are one name. '' for a string with no letter or digit.
String foldPersonName(String s) {
  final out = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    if (r >= 0x0300 && r <= 0x036F) continue; // a Latin mark written separately
    final folded = _folds[r];
    if (folded != null) {
      out.write(folded);
    } else {
      final c = String.fromCharCode(r);
      if (_nameRune.hasMatch(c)) out.write(c);
    }
  }
  return out.toString();
}

/// [foldPersonName] for a work's title, with the subtitle dropped: a reader's "Dune: Deluxe Edition" is a source's
/// "Dune".
String foldWorkTitle(String s) {
  var t = s.trim();
  for (final cut in const [':', '—', '–', ' - ', ' (', ';']) {
    final i = t.indexOf(cut);
    if (i > 0) t = t.substring(0, i);
  }
  return foldPersonName(t);
}

// ---- one person ----

/// Which suppliers a role is asked of, and in whose order two descriptions of one person are believed.
enum PersonFamily { book, speaker, screen, company }

PersonFamily familyOf(String kind) => switch (kind) {
  'speaker' => PersonFamily.speaker,
  'actor' || 'director' => PersonFamily.screen,
  'studio' || 'publisher' => PersonFamily.company,
  _ => PersonFamily.book,
};

List<String> _sourceOrder(PersonFamily f) => switch (f) {
  PersonFamily.speaker => const ['wikidata', 'openlibrary'],
  PersonFamily.screen => const ['tmdb', 'wikidata', 'openlibrary'],
  PersonFamily.company => const ['igdb', 'wikidata'],
  PersonFamily.book => const ['openlibrary', 'wikidata', 'tmdb'],
};

/// One person, or one company, as the sources describe them.
class Candidate {
  Candidate([this.source = '']);

  /// The source this description came from; '' once two are merged.
  final String source;

  String name = '', about = '', born = '', died = '', founded = '', bio = '';

  /// The pictures' addresses.
  String image = '', signature = '';

  /// Their id in each source that has them.
  String openLibrary = '', wikidata = '', tmdb = '', igdb = '';

  List<String> works = [];
  int worksTotal = 0;
  List<String> sources = [];
  Map<String, String> links = {};

  /// Whether a source calls them exactly the name searched.
  bool exact = false;
  bool human = false;
  final _keys = <String>[];

  /// Whether a source says something of them beyond a name and some titles: a Wikidata id, a year, a picture, a
  /// description or a biography. The rest are bare records, such as the empty duplicates a catalogue keeps.
  bool get identified =>
      wikidata.isNotEmpty ||
      born.isNotEmpty ||
      died.isNotEmpty ||
      founded.isNotEmpty ||
      image.isNotEmpty ||
      about.isNotEmpty ||
      bio.isNotEmpty;

  void _key(String source, String id) {
    if (id.isNotEmpty) _keys.add('$source:$id');
  }

  /// Takes a duplicate record of this person in: what they had nothing of, and its works.
  void _absorb(Candidate other) {
    String first(String held, String found) => held.isEmpty ? found : held;
    about = first(about, other.about);
    born = first(born, other.born);
    died = first(died, other.died);
    founded = first(founded, other.founded);
    bio = first(bio, other.bio);
    image = first(image, other.image);
    signature = first(signature, other.signature);
    openLibrary = first(openLibrary, other.openLibrary);
    tmdb = first(tmdb, other.tmdb);
    igdb = first(igdb, other.igdb);
    // read before the two lists are joined
    _WorksCount countOf(Candidate c) => (
      total: c.worksTotal,
      listed: c.works.length,
      selection: c.sources.every((s) => s == 'wikidata' || s == 'wikipedia'),
    );
    final counts = [countOf(this), countOf(other)];
    for (final e in other.links.entries) {
      links.putIfAbsent(e.key, () => e.value);
    }
    final titles = {for (final w in works) foldPersonName(w)};
    works = [
      ...works,
      for (final w in other.works)
        if (titles.add(foldPersonName(w))) w,
    ];
    worksTotal = _joinedTotal(works.length, counts);
    sources = _inSourceOrder({...sources, ...other.sources});
    _keys.addAll(other._keys);
  }

  /// Whether this is the person a record says it is.
  bool isIdentity(String source, String id) =>
      id.isNotEmpty &&
      (id ==
              switch (source) {
                'openlibrary' => openLibrary,
                'wikidata' => wikidata,
                'tmdb' => tmdb,
                'igdb' => igdb,
                _ => '',
              } ||
          // a duplicate record merged into them keeps its id
          _keys.contains('$source:$id'));

  /// The address the server reads a person from: what a picked person is answered with there.
  String linkFor(String kind) {
    final company = familyOf(kind) == PersonFamily.company;
    if (wikidata.isNotEmpty) return 'https://www.wikidata.org/wiki/$wikidata';
    if (!company && openLibrary.isNotEmpty) {
      return 'https://openlibrary.org/authors/$openLibrary';
    }
    if (!company && tmdb.isNotEmpty) {
      return 'https://www.themoviedb.org/person/$tmdb';
    }
    return links['wikipedia'] ?? '';
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'about': about,
    'born': born,
    'died': died,
    'founded': founded,
    'bio': bio,
    'image': image,
    'signature': signature,
    'openlibrary': openLibrary,
    'wikidata': wikidata,
    'tmdb': tmdb,
    'igdb': igdb,
    'works': works,
    'works_total': worksTotal,
    'sources': sources,
    'links': links,
  };

  static Candidate? fromJson(Object? j) {
    if (j is! Map) return null;
    List<String> strings(Object? v) => [
      if (v is List)
        for (final x in v) '$x',
    ];
    final links = j['links'];
    return Candidate()
      ..name = _str(j['name'])
      ..about = _str(j['about'])
      ..born = _str(j['born'])
      ..died = _str(j['died'])
      ..founded = _str(j['founded'])
      ..bio = _str(j['bio'])
      ..image = _str(j['image'])
      ..signature = _str(j['signature'])
      ..openLibrary = _str(j['openlibrary'])
      ..wikidata = _str(j['wikidata'])
      ..tmdb = _str(j['tmdb'])
      ..igdb = _str(j['igdb'])
      ..works = strings(j['works'])
      ..worksTotal = _num(j['works_total'])
      ..sources = strings(j['sources'])
      ..links = {
        if (links is Map)
          for (final e in links.entries) '${e.key}': '${e.value}',
      };
  }
}

// ---- merging ----

/// Joins the descriptions that share a key and describes each person once, in the order first met.
List<Candidate> _merge(List<Candidate> nodes, PersonFamily family) {
  final parent = List<int>.generate(nodes.length, (i) => i);
  int find(int i) => parent[i] == i ? i : parent[i] = find(parent[i]);
  final seen = <String, int>{};
  for (var i = 0; i < nodes.length; i++) {
    for (final k in nodes[i]._keys) {
      final j = seen[k];
      if (j != null) {
        parent[find(i)] = find(j);
      } else {
        seen[k] = i;
      }
    }
  }
  final groups = <int, List<Candidate>>{};
  for (var i = 0; i < nodes.length; i++) {
    (groups[find(i)] ??= []).add(nodes[i]);
  }
  final order = _sourceOrder(family);
  int rank(Candidate c) {
    final i = order.indexOf(c.source);
    return i < 0 ? order.length : i;
  }

  return [
    for (final g in groups.values)
      _combine(
        [for (final c in g.indexed) c]..sort((a, b) {
          final r = rank(a.$2) - rank(b.$2);
          return r != 0 ? r : a.$1 - b.$1;
        }),
      ),
  ];
}

/// One person from the descriptions that are them, the first one's word first, except where Wikidata is the better
/// witness: the full name, the dates, the description and the signature.
Candidate _combine(List<(int, Candidate)> ordered) {
  final g = [for (final c in ordered) c.$2];
  final p = Candidate();
  String first(String held, String found) => held.isEmpty ? found : held;
  final wd = g.where((c) => c.source == 'wikidata').firstOrNull;
  for (final n in [?wd, ...g]) {
    p
      ..name = first(p.name, n.name)
      ..about = first(p.about, n.about)
      ..born = first(p.born, n.born)
      ..died = first(p.died, n.died)
      ..founded = first(p.founded, n.founded)
      ..signature = first(p.signature, n.signature);
  }
  final titles = <String>{};
  final sources = <String>{};
  final counts = <_WorksCount>[];
  for (final n in g) {
    p
      ..exact = p.exact || n.exact
      ..human = p.human || n.human
      ..bio = first(p.bio, n.bio)
      ..image = first(p.image, n.image)
      ..openLibrary = first(p.openLibrary, n.openLibrary)
      ..wikidata = first(p.wikidata, n.wikidata)
      ..tmdb = first(p.tmdb, n.tmdb)
      ..igdb = first(p.igdb, n.igdb);
    for (final e in n.links.entries) {
      p.links.putIfAbsent(e.key, () => e.value);
    }
    for (final w in n.works) {
      final f = foldPersonName(w);
      if (f.isNotEmpty && titles.add(f)) p.works.add(w);
    }
    counts.add((
      total: n.worksTotal,
      listed: n.works.length,
      selection: n.source == 'wikidata',
    ));
    sources.add(n.source);
  }
  p.worksTotal = _joinedTotal(p.works.length, counts);
  if (sources.contains('wikidata') && (p.links['wikipedia'] ?? '').isNotEmpty) {
    sources
      ..remove('wikidata')
      ..add('wikipedia');
  }
  p.sources = _inSourceOrder(sources);
  for (final n in g) {
    p._keys.addAll(n._keys);
  }
  return p;
}

/// One record's word on a person's works: how many it counts and how many titles it listed. [selection] marks a list
/// that was never all of them, which is what Wikidata's "notable works" are.
typedef _WorksCount = ({int total, int listed, bool selection});

/// How many works a person has where several records count them, [union] being the different titles all of them listed.
/// Adding the counts would count a work two of them list twice, so the union is the number only where every record
/// listed all it counts; otherwise the largest count is what is known.
int _joinedTotal(int union, List<_WorksCount> counts) {
  final said = [
    for (final c in counts)
      if (c.total > 0) c,
  ];
  var largest = 0;
  var whole = true;
  for (final c in said) {
    if (c.total > largest) largest = c.total;
    whole = whole && !c.selection && c.listed >= c.total;
  }
  if (said.length < 2) return largest > union ? largest : union;
  return whole ? union : largest;
}

List<String> _inSourceOrder(Set<String> sources) => [
  for (final s in const [
    'tmdb',
    'igdb',
    'wikipedia',
    'wikidata',
    'openlibrary',
  ])
    if (sources.contains(s)) s,
];

/// Joins to one identified namesake every record with no Wikidata id whose years are all theirs: a second catalogue
/// entry that says only "died 1941" is the poet who died then. One whose years fit two namesakes, or none, stays.
void _mergeByYears(List<Candidate> people) {
  List<String> years(Candidate c) => [c.born, c.died, c.founded];
  bool fits(Candidate record, Candidate of) {
    final theirs = years(of);
    return years(record).indexed
        .every((y) => y.$2.isEmpty || y.$2 == theirs[y.$1]);
  }

  // again after each, since a record joined may leave another with only one namesake it can be
  for (var joined = true; joined;) {
    joined = false;
    for (final record in people) {
      if (record.wikidata.isNotEmpty || years(record).every((y) => y.isEmpty)) {
        continue;
      }
      bool namesake(Candidate p) =>
          record.exact && p.exact ||
          foldPersonName(p.name) == foldPersonName(record.name);
      final same = [
        for (final p in people)
          if (p != record && namesake(p) && fits(record, p)) p,
      ];
      if (same.length != 1) continue;
      same.single._absorb(record);
      people.remove(record);
      joined = true;
      break;
    }
  }
}

/// Puts the people with the most to show first, so a list cut short loses the bare records.
void _rank(List<Candidate> list) {
  int score(Candidate p) =>
      (p.works.length < 5 ? p.works.length : 5) +
      p.sources.length +
      (p.signature.isNotEmpty ? 4 : 0) +
      (p.image.isNotEmpty ? 3 : 0) +
      (p.born.isNotEmpty || p.died.isNotEmpty || p.founded.isNotEmpty ? 2 : 0) +
      (p.about.isNotEmpty ? 2 : 0);
  final at = {for (final (i, p) in list.indexed) p: i};
  list.sort((a, b) {
    final d = score(b) - score(a);
    return d != 0 ? d : at[a]! - at[b]!;
  });
}

// ---- asking ----

/// The answer to a GET, or null for a record that is not there. Any other failure is a source that did not answer: a
/// list built from the others would be offered as everybody, so there is none.
Future<Map<Object?, Object?>?> _get(LookupHttp web, Uri url) async {
  // a busy source is waited for, as the server waits: one "try again in a second" must not end the lookup
  final answer = await web.get(url, patient: true);
  if (answer.status == 404) return null;
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  return _map(answer.json);
}

final _fourDigits = RegExp(r'[0-9]{4}');
String _year(String s) => _fourDigits.firstMatch(s)?.group(0) ?? '';

// ---- Open Library ----

const _openLibrary = 'https://openlibrary.org';

Future<List<Candidate>> _openLibraryPeople(
  LookupHttp web,
  String name,
  String key,
) async {
  final body = await _get(
    web,
    Uri.parse('$_openLibrary/search/authors.json')
        .replace(queryParameters: {'q': name, 'limit': '20'}),
  );
  final all =
      <({String id, String name, String born, String died, int n, bool exact})>[
        for (final d in _maps(body?['docs']))
          if (_str(d['key']).isNotEmpty)
            (
              id: _str(d['key']).replaceFirst('/authors/', ''),
              name: _str(d['name']),
              born: _str(d['birth_date']),
              died: _str(d['death_date']),
              n: _num(d['work_count']),
              exact:
                  foldPersonName(_str(d['name'])) == key ||
                  (d['alternate_names'] is List &&
                      (d['alternate_names'] as List).any(
                        (a) => foldPersonName('$a') == key,
                      )),
            ),
      ];
  final exact = [
    for (final d in all)
      if (d.exact) d,
  ];
  // which of too many to describe: the dated, then the fuller. Never which one is meant.
  final picks = [...(exact.isEmpty ? all : exact)]
    ..sort((a, b) {
      final dated = (b.born.isNotEmpty ? 1 : 0) - (a.born.isNotEmpty ? 1 : 0);
      return dated != 0 ? dated : b.n - a.n;
    });
  final out = <Candidate>[];
  for (final d in picks.take(maxPerSource)) {
    final n =
        await _openLibraryPerson(web, d.id) ??
        (Candidate('openlibrary')
          ..openLibrary = d.id
          .._key('openlibrary', d.id));
    if (n.name.isEmpty) n.name = d.name;
    if (n.born.isEmpty) n.born = _year(d.born);
    if (n.died.isEmpty) n.died = _year(d.died);
    if (d.n > n.worksTotal) n.worksTotal = d.n;
    n.exact = d.exact;
    // a record with nothing on it is a catalogue's stray line, not a person anybody could pick
    if (n.worksTotal == 0 &&
        n.born.isEmpty &&
        n.died.isEmpty &&
        n.wikidata.isEmpty &&
        n.image.isEmpty) {
      continue;
    }
    out.add(n);
  }
  return out;
}

/// One author record and its works, null when Open Library has no such record.
Future<Candidate?> _openLibraryPerson(LookupHttp web, String id) async {
  final address = '$_openLibrary/authors/${Uri.encodeComponent(id)}';
  final a = await _get(web, Uri.parse('$address.json'));
  if (a == null) return null;
  final bio = a['bio'];
  final n = Candidate('openlibrary')
    ..name = _str(a['fuller_name']).isNotEmpty
        ? _str(a['fuller_name'])
        : _str(a['name'])
    ..bio = _str(bio is Map ? bio['value'] : bio)
    ..born = _year(_str(a['birth_date']))
    ..died = _year(_str(a['death_date']))
    ..openLibrary = id
    ..wikidata = _str(_map(a['remote_ids'])['wikidata'])
    ..links = {'openlibrary': address};
  n
    .._key('openlibrary', id)
    .._key('wikidata', n.wikidata);
  if (_str(a['wikipedia']).contains('wikipedia.org/wiki/')) {
    n.links['wikipedia'] = _str(a['wikipedia']);
  }
  final photo = [
    if (a['photos'] is List)
      for (final p in a['photos'] as List)
        if (_num(p) > 0) _num(p),
  ].firstOrNull;
  if (photo != null) {
    n.image = 'https://covers.openlibrary.org/a/id/$photo-L.jpg';
  }
  final works = await _get(web, Uri.parse('$address/works.json?limit=50'));
  n.works = [
    for (final e in _maps(works?['entries']))
      if (_str(e['title']).isNotEmpty) _str(e['title']),
  ];
  n.worksTotal = n.works.length;
  return n;
}

// ---- Wikidata ----

const _wikidata = 'https://www.wikidata.org';

final _itemId = RegExp(r'^Q[1-9]\d*$');

/// The items [ids] name, in batches; a missing one is left out.
Future<Map<String, Map<Object?, Object?>>> _entities(
  LookupHttp web,
  List<String> ids, [
  String props = 'labels|aliases|descriptions|claims|sitelinks',
]) async {
  final out = <String, Map<Object?, Object?>>{};
  for (var i = 0; i < ids.length; i += 20) {
    final batch = ids.sublist(i, i + 20 < ids.length ? i + 20 : ids.length);
    final body = await _get(
      web,
      Uri.parse('$_wikidata/w/api.php').replace(
        queryParameters: {
          'action': 'wbgetentities',
          'ids': batch.join('|'),
          'props': props,
          'languages': 'en|mul',
          'sitefilter': 'enwiki',
          'format': 'json',
        },
      ),
    );
    for (final e in _map(body?['entities']).entries) {
      final v = _map(e.value);
      if (!v.containsKey('missing')) out['${e.key}'] = v;
    }
  }
  return out;
}

/// A property's statements, preferred ones first and deprecated ones left out.
List<Map<Object?, Object?>> _statements(
  Map<Object?, Object?> entity,
  String property,
) {
  final all = _maps(_map(entity['claims'])[property]);
  return [
    ...all.where((s) => s['rank'] == 'preferred'),
    ...all.where((s) => s['rank'] != 'preferred' && s['rank'] != 'deprecated'),
  ];
}

Object? _value(Map<Object?, Object?> statement) =>
    _map(_map(statement['mainsnak'])['datavalue'])['value'];

List<String> _values(Map<Object?, Object?> e, String property) => [
  for (final s in _statements(e, property))
    if (_str(_value(s)).isNotEmpty) _str(_value(s)),
];

List<String> _items(Map<Object?, Object?> e, String property) => [
  for (final s in _statements(e, property))
    if (_str(_map(_value(s))['id']).isNotEmpty) _str(_map(_value(s))['id']),
];

/// The year a time property states, where it states one to the year or closer.
String _lifeYear(Map<Object?, Object?> e, String property) {
  for (final s in _statements(e, property)) {
    final v = _map(_value(s));
    final time = _str(v['time']);
    if (time.isEmpty || (v['precision'] != null && _num(v['precision']) < 9)) {
      continue;
    }
    final m = RegExp(r'^([+-])0*(\d+)-').firstMatch(time);
    if (m != null) return m[1] == '-' ? '-${m[2]}' : m[2]!;
  }
  return '';
}

String _label(Map<Object?, Object?> e) {
  final en = _str(_map(_map(e['labels'])['en'])['value']);
  return en.isNotEmpty ? en : _str(_map(_map(e['labels'])['mul'])['value']);
}

final _qualifier = RegExp(r'\s*\([^()]*\)\s*$');

/// One item as a person; [Candidate.exact] is whether it is called [key].
Candidate _wikidataPerson(String id, Map<Object?, Object?> e, String key) {
  final n = Candidate('wikidata')
    ..wikidata = id
    .._key('wikidata', id);
  final label = _label(e);
  var birthName = '';
  for (final s in _statements(e, 'P1477')) {
    final v = _map(_value(s));
    if (v['language'] == 'en' || v['language'] == 'mul') {
      birthName = _str(v['text']);
      break;
    }
  }
  n
    ..name = birthName.isNotEmpty ? birthName : label
    ..about = _str(_map(_map(e['descriptions'])['en'])['value']);
  final called = <String>[
    label,
    _str(_map(_map(e['labels'])['mul'])['value']),
    n.name,
    for (final lang in const ['en', 'mul'])
      for (final a in _maps(_map(e['aliases'])[lang])) _str(a['value']),
  ];
  final article = _str(_map(_map(e['sitelinks'])['enwiki'])['title']);
  if (article.isNotEmpty) {
    final slug = article.replaceAll(' ', '_');
    n.links['wikipedia'] =
        'https://en.wikipedia.org/wiki/${Uri.encodeComponent(slug)}';
    n._key('wikipedia', slug);
    called.add(article.replaceFirst(_qualifier, ''));
  }
  n.exact = called.any((c) => foldPersonName(c) == key);
  n.human = _items(e, 'P31').contains('Q5');
  if (n.human) {
    n
      ..born = _lifeYear(e, 'P569')
      ..died = _lifeYear(e, 'P570');
  } else {
    n.founded = _lifeYear(e, 'P571');
  }
  String file(String property) =>
      commonsFileUrl(_values(e, property).firstOrNull ?? '');
  n
    ..image = file('P18')
    ..signature = file('P109');
  for (final ol in _values(e, 'P648')) {
    // P648 holds works' and editions' ids too; an author's ends in A
    if (ol.endsWith('A')) {
      n._key('openlibrary', ol);
      if (n.openLibrary.isEmpty) n.openLibrary = ol;
    }
  }
  for (final tm in _values(e, 'P4985')) {
    n._key('tmdb', tm);
    if (n.tmdb.isEmpty) {
      n.tmdb = tm;
      n.links['tmdb'] = 'https://www.themoviedb.org/person/$tm';
    }
  }
  if (n.openLibrary.isNotEmpty) {
    n.links['openlibrary'] = '$_openLibrary/authors/${n.openLibrary}';
  }
  n.links['wikidata'] = '$_wikidata/wiki/$id';
  return n;
}

final _companyWords = RegExp(
  r'compan|studio|developer|publish|imprint|distribut|record label|corporation|enterprise|business|press\b',
  caseSensitive: false,
);

/// The people (or companies) Wikidata knows by name, and the items another source named ([refs]), whatever those are
/// called.
Future<List<Candidate>> _wikidataPeople(
  LookupHttp web,
  String name,
  String key,
  PersonFamily family,
  List<String> refs,
) async {
  final found = await _get(
    web,
    Uri.parse('$_wikidata/w/api.php').replace(
      queryParameters: {
        'action': 'wbsearchentities',
        'search': name,
        'language': 'en',
        'uselang': 'en',
        'type': 'item',
        'limit': '20',
        'format': 'json',
      },
    ),
  );
  final ids = <String>{
    for (final id in refs)
      if (_itemId.hasMatch(id)) id,
    for (final s in _maps(found?['search']))
      if (_itemId.hasMatch(_str(s['id']))) _str(s['id']),
  };
  if (ids.isEmpty) return const [];
  final items = await _entities(web, [...ids]);
  var all = <Candidate>[];
  for (final id in ids) {
    final e = items[id];
    if (e == null) continue;
    final n = _wikidataPerson(id, e, key);
    if (!refs.contains(id)) {
      if (family == PersonFamily.company) {
        if (n.human || !_companyWords.hasMatch(n.about)) continue;
      } else if (!n.human) {
        continue;
      }
      if (n.about.isEmpty &&
          n.image.isEmpty &&
          n.born.isEmpty &&
          (n.links['wikipedia'] ?? '').isEmpty &&
          _items(e, 'P800').isEmpty) {
        continue; // a bare item: nothing to tell anybody by
      }
    }
    all.add(n);
  }
  if (all.any((n) => n.exact)) {
    all = [
      for (final n in all)
        if (n.exact || refs.contains(n.wikidata)) n,
    ];
  }
  all = all.take(maxPerSource).toList();
  await _addWorks(web, all, items);
  return all;
}

/// Names each person's notable works (P800). A batch that fails costs the titles and nothing else.
Future<void> _addWorks(
  LookupHttp web,
  List<Candidate> people,
  Map<String, Map<Object?, Object?>> items,
) async {
  final of = {
    for (final n in people)
      n: _items(items[n.wikidata] ?? const {}, 'P800').take(8).toList(),
  };
  final ids = {for (final l in of.values) ...l};
  if (ids.isEmpty) return;
  final Map<String, Map<Object?, Object?>> works;
  try {
    works = await _entities(web, [...ids], 'labels');
  } on LookupError {
    return;
  }
  for (final e in of.entries) {
    e.key.works = [
      for (final id in e.value)
        if (_label(works[id] ?? const {}).isNotEmpty) _label(works[id]!),
    ];
    e.key.worksTotal = e.key.works.length;
  }
}

/// Gives each person with an English article its first paragraph where their own source has none (a speaker's is the
/// article's). A request that fails leaves what there was.
Future<void> _addBios(
  LookupHttp web,
  List<Candidate> people,
  PersonFamily family,
) async {
  final at = <String, Candidate>{};
  for (final p in people) {
    final u = Uri.tryParse(p.links['wikipedia'] ?? '');
    if (u == null || !u.path.startsWith('/wiki/')) continue;
    if (p.bio.isNotEmpty && family != PersonFamily.speaker) continue;
    at[Uri.decodeComponent(u.path.substring(6)).replaceAll('_', ' ')] = p;
  }
  if (at.isEmpty) return;
  try {
    final body = await _get(
      web,
      Uri.parse('https://en.wikipedia.org/w/api.php').replace(
        queryParameters: {
          'action': 'query',
          'titles': at.keys.take(20).join('|'),
          'prop': 'extracts',
          'exintro': '1',
          'explaintext': '1',
          'exlimit': 'max',
          'format': 'json',
          'formatversion': '2',
        },
      ),
    );
    for (final page in _maps(_map(body?['query'])['pages'])) {
      final first = _str(page['extract']).split('\n').first;
      if (first.isNotEmpty) at[_str(page['title'])]?.bio = first;
    }
  } on LookupError {
    return;
  }
}

// ---- TMDB ----

Future<Map<Object?, Object?>?> _tmdb(
  LookupHttp web,
  String key,
  String path, [
  Map<String, String> query = const {},
]) async {
  // a v4 token goes in the header; a v3 key is a query parameter
  final bearer = key.startsWith('ey');
  final answer = await web.get(
    Uri.parse('https://api.themoviedb.org/3$path')
        .replace(queryParameters: {...query, if (!bearer) 'api_key': key}),
    headers: {if (bearer) 'Authorization': 'Bearer $key'},
    patient: true,
  );
  if (answer.status == 401) {
    throw const LookupError(LookupFailure.auth, status: 401);
  }
  if (answer.status == 404) return null;
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  return _map(answer.json);
}

/// One TMDB person with their ids and credits; null when TMDB has no such record.
Future<Candidate?> _tmdbPerson(LookupHttp web, String key, String id) async {
  final r = await _tmdb(web, key, '/person/${Uri.encodeComponent(id)}', {
    'append_to_response': 'external_ids,combined_credits',
  });
  if (r == null || _str(r['name']).isEmpty) return null;
  final ids = _map(r['external_ids']);
  final picture = _str(r['profile_path']);
  final n = Candidate('tmdb')
    ..name = _str(r['name'])
    ..bio = _str(r['biography'])
    ..born = _year(_str(r['birthday']))
    ..died = _year(_str(r['deathday']))
    ..image = picture.isEmpty ? '' : 'https://image.tmdb.org/t/p/h632$picture'
    ..tmdb = id
    ..wikidata = _str(ids['wikidata_id'])
    ..links = {'tmdb': 'https://www.themoviedb.org/person/$id'};
  n
    .._key('tmdb', id)
    .._key('wikidata', n.wikidata);
  final imdb = _str(ids['imdb_id']);
  if (imdb.isNotEmpty) {
    n.links['imdb'] = 'https://www.imdb.com/name/${Uri.encodeComponent(imdb)}/';
  }
  if (_num(ids['tvdb_id']) != 0) {
    n.links['tvdb'] = 'https://thetvdb.com/people/${_num(ids['tvdb_id'])}';
  }
  // what they are known for first: a director's films, an actor's roles
  List<Map<Object?, Object?>> byVotes(Object? v) =>
      _maps(v)..sort((a, b) => _num(b['vote_count']) - _num(a['vote_count']));
  final credits = _map(r['combined_credits']);
  final crew = byVotes(credits['crew']);
  final list = [
    if (_str(r['known_for_department']) == 'Directing')
      ...crew.where((c) => c['job'] == 'Director'),
    ...byVotes(credits['cast']),
    ...crew,
  ];
  final seen = <String>{};
  n.works = [
    for (final c in list)
      if (_str(c['title'] ?? c['name']).isNotEmpty &&
          seen.add(foldPersonName(_str(c['title'] ?? c['name']))))
        _str(c['title'] ?? c['name']),
  ];
  n.worksTotal = n.works.length;
  return n;
}

/// TMDB's people called [name], or, where it calls nobody that and [exactOnly] is not asked for, whoever its search
/// returned.
Future<List<Candidate>> _tmdbPeople(
  LookupHttp web,
  String apiKey,
  String name,
  String key, {
  bool exactOnly = false,
}) async {
  final r = await _tmdb(web, apiKey, '/search/person', {'query': name});
  final all = _maps(r?['results']);
  final exact = [
    for (final h in all)
      if (foldPersonName(_str(h['name'])) == key) h,
  ];
  final out = <Candidate>[];
  for (final h in (exact.isEmpty && !exactOnly ? all : exact).take(
    maxPerSource,
  )) {
    if (_num(h['id']) == 0) continue;
    final n = await _tmdbPerson(web, apiKey, '${_num(h['id'])}');
    if (n == null) continue;
    n.exact =
        foldPersonName(n.name) == key || foldPersonName(_str(h['name'])) == key;
    if (n.image.isEmpty && n.bio.isEmpty && n.born.isEmpty && n.works.isEmpty) {
      continue;
    }
    out.add(n);
  }
  return out;
}

/// A speaker's people on TMDB: exactly [name] and only exactly, with the Wikidata items TMDB names for them that
/// [asked] does not already hold. TMDB's search answers with whoever is nearest, so a near name is nobody.
Future<List<Candidate>> _screenSpeakers(
  LookupHttp web,
  String apiKey,
  String name,
  String key,
  List<String> asked,
) async {
  final nodes = await _tmdbPeople(web, apiKey, name, key, exactOnly: true);
  final refs = {
    for (final n in nodes)
      if (_itemId.hasMatch(n.wikidata) && !asked.contains(n.wikidata))
        n.wikidata,
  };
  if (refs.isEmpty) return nodes;
  final items = await _entities(web, [...refs]);
  final more = [
    for (final id in refs)
      if (items[id] case final e?) _wikidataPerson(id, e, key),
  ];
  await _addWorks(web, more, items);
  return [...nodes, ...more];
}

// ---- IGDB ----

List<Candidate> _companyNodes(List<Map<Object?, Object?>> found, String key) {
  final out = <Candidate>[];
  for (final c in found) {
    final id = _num(c['id']) == 0 ? '' : '${_num(c['id'])}';
    final n = Candidate('igdb')
      ..name = _str(c['name'])
      ..bio = _str(c['description'])
      ..igdb = id
      ..exact = foldPersonName(_str(c['name'])) == key;
    n._key('igdb', id);
    final start = _num(c['start_date']);
    if (start != 0) {
      n.founded =
          '${DateTime.fromMillisecondsSinceEpoch(start * 1000, isUtc: true).year}';
    }
    if (_str(c['url']).isNotEmpty) n.links['igdb'] = _str(c['url']);
    for (final w in _maps(c['websites'])) {
      final url = _str(w['url']);
      if (url.isEmpty) continue;
      switch (_num(w['category'])) {
        case 1:
          n.links['official'] = url;
        case 4:
          n.links['wikipedia'] = url;
          final at = url.indexOf('en.wikipedia.org/wiki/');
          if (at >= 0) {
            n._key('wikipedia', Uri.decodeComponent(url.substring(at + 22)));
          }
      }
    }
    n.image = igdbCoverUrl(_str(_map(c['logo'])['image_id']));
    final seen = <String>{};
    n.works = [
      for (final g in [..._maps(c['developed']), ..._maps(c['published'])])
        if (_str(g['name']).isNotEmpty &&
            seen.add(foldPersonName(_str(g['name']))))
          _str(g['name']),
    ];
    n.worksTotal = n.works.length;
    out.add(n);
  }
  return out;
}

/// Everybody the role's suppliers know by name: those a source calls exactly that, or, where none does, whoever their
/// searches returned; a speaker whom neither Open Library nor Wikidata calls exactly that is asked of TMDB as well,
/// for exactly that name. The order is most to show first and means nothing else. Throws [LookupError] for a supplier that did not answer.
Future<List<Candidate>> searchPeople(
  PhoneLookups phone,
  String kind,
  String name,
) async {
  await phone.ready();
  final key = foldPersonName(name);
  if (key.isEmpty) return const [];
  final web = phone.web;
  final family = familyOf(kind);
  var nodes = <Candidate>[];
  switch (family) {
    case PersonFamily.book || PersonFamily.speaker:
      nodes = await _openLibraryPeople(web, name.trim(), key);
    case PersonFamily.screen:
      final tmdb = phone.tmdb;
      if (tmdb != null) {
        nodes = await _tmdbPeople(web, tmdb.key, name.trim(), key);
      }
    case PersonFamily.company:
      final igdb = phone.igdb;
      if (igdb != null) {
        nodes = _companyNodes(
          await igdb.companies(
            'search ${Igdb.quoted(name)}; limit $maxPerSource;',
          ),
          key,
        );
        if (nodes.any((n) => n.exact)) {
          nodes = [
            for (final n in nodes)
              if (n.exact) n,
          ];
        }
      }
  }
  final refs = [
    for (final n in nodes)
      if (n.wikidata.isNotEmpty) n.wikidata,
  ];
  nodes = [
    ...nodes,
    ...await _wikidataPeople(web, name.trim(), key, family, refs),
  ];
  final tmdb = phone.tmdb;
  if (family == PersonFamily.speaker &&
      tmdb != null &&
      !nodes.any((n) => n.exact)) {
    nodes.addAll(await _screenSpeakers(web, tmdb.key, name.trim(), key, refs));
  }
  var out = _merge(nodes, family);
  if (out.any((p) => p.exact)) {
    out = [
      for (final p in out)
        if (p.exact) p,
    ];
  }
  _mergeByYears(out);
  await _addBios(web, out, family);
  _rank(out);
  return out;
}

/// Whether [p] lists one of [titles], the reader's works crediting the name.
bool Function(Candidate) _holds(Iterable<String> titles) {
  final mine = {
    for (final t in titles)
      if (foldWorkTitle(t).isNotEmpty) foldWorkTitle(t),
  };
  return (p) => p.works.any((w) => mine.contains(foldWorkTitle(w)));
}

/// The people of [people] who count as different people of the name: those a source calls exactly it, where any is.
/// Beside an identified one, a bare record is not offered unless it holds one of the reader's [titles]. Those the
/// library knows something of come first, so a list cut short cannot lose them.
List<Candidate> namesakesOf(List<Candidate> people, Iterable<String> titles) {
  var pool = [
    for (final p in people)
      if (p.exact) p,
  ];
  if (pool.isEmpty) pool = [...people];
  final holds = _holds(titles);
  if (pool.any((p) => p.identified)) {
    pool = [
      for (final p in pool)
        if (p.identified || holds(p)) p,
    ];
  }
  return [...pool.where(holds), ...pool.where((p) => !holds(p))];
}

/// The library's say between namesakes: the one person, or the people to ask the reader about. One left of
/// [namesakesOf] is taken; of several, the identified one whose works hold one of [titles], if only one does. A bare
/// record is taken for holding a work only where nobody is identified.
({Candidate? one, List<Candidate> ask}) settlePeople(
  List<Candidate> people,
  Iterable<String> titles,
) {
  final pool = namesakesOf(people, titles);
  if (pool.length == 1) return (one: pool.single, ask: const []);
  final holds = _holds(titles);
  final anyIdentified = pool.any((p) => p.identified);
  final deciding = [
    for (final p in pool)
      if (holds(p) && (p.identified || !anyIdentified)) p,
  ];
  if (deciding.length == 1) return (one: deciding.single, ask: const []);
  return (one: null, ask: pool.take(maxOptions).toList());
}

// ---- one person, by link ----

/// What a pasted address names: a source and an id there.
typedef PersonLink = ({String source, String id});

/// Reads a pasted Wikipedia, Wikidata, Open Library or TMDB address for its ids; it is never asked for as written.
PersonLink? parsePersonLink(String link) {
  var s = link.trim();
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null || (u.scheme != 'http' && u.scheme != 'https')) return null;
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  RegExpMatch? path(String re) => RegExp(re).firstMatch(u.path);
  if (host == 'openlibrary.org') {
    final m = path(r'^/authors/(OL\d+A)(/|$)');
    if (m != null) return (source: 'openlibrary', id: m[1]!);
  } else if (host == 'wikidata.org' || host == 'm.wikidata.org') {
    final m = path(r'^/(?:wiki|entity)/(Q[1-9]\d*)/?$');
    if (m != null) return (source: 'wikidata', id: m[1]!);
  } else if (host == 'themoviedb.org') {
    final m = path(r'^/person/(\d+)(-[^/]*)?/?$');
    if (m != null) return (source: 'tmdb', id: m[1]!);
  } else if (host.endsWith('.wikipedia.org')) {
    final lang = host
        .substring(0, host.length - '.wikipedia.org'.length)
        .replaceFirst(RegExp(r'\.m$'), '');
    final m = path(r'^/wiki/(.+)$');
    if (RegExp(r'^[a-z][a-z-]{1,11}$').hasMatch(lang) && m != null) {
      final title = Uri.decodeComponent(m[1]!);
      if (!RegExp(r'[|#<>\[\]{}]').hasMatch(title)) {
        return (source: 'wikipedia', id: '$lang:$title');
      }
    }
  }
  return null;
}

Future<String> _itemOfArticle(LookupHttp web, String ref) async {
  final cut = ref.indexOf(':');
  final body = await _get(
    web,
    Uri.parse('https://${ref.substring(0, cut)}.wikipedia.org/w/api.php')
        .replace(
          queryParameters: {
            'action': 'query',
            'titles': ref.substring(cut + 1).replaceAll('_', ' '),
            'redirects': '1',
            'prop': 'pageprops',
            'ppprop': 'disambiguation|wikibase_item',
            'format': 'json',
            'formatversion': '2',
          },
        ),
  );
  final pages = _maps(_map(body?['query'])['pages']);
  if (pages.length != 1 || pages.first['missing'] == true) return '';
  final props = _map(pages.first['pageprops']);
  if (props.containsKey('disambiguation')) return '';
  return _str(props['wikibase_item']);
}

/// The one person [ref] names, with what the other sources they are cross-referenced to add. Null for no such record,
/// or one that is not a person (for a studio or a publisher, not a company).
Future<Candidate?> personByLink(
  PhoneLookups phone,
  String kind,
  PersonLink ref,
) async {
  await phone.ready();
  final web = phone.web;
  final family = familyOf(kind);
  final tmdb = phone.tmdb;
  final nodes = <Candidate>[];
  var item = '';
  switch (ref.source) {
    case 'openlibrary':
      final n = await _openLibraryPerson(web, ref.id);
      if (n == null) return null;
      item = n.wikidata;
      nodes.add(n);
    case 'tmdb':
      if (tmdb == null) return null;
      final n = await _tmdbPerson(web, tmdb.key, ref.id);
      if (n == null) return null;
      item = n.wikidata;
      nodes.add(n);
    case 'wikidata':
      item = ref.id;
    case 'wikipedia':
      item = await _itemOfArticle(web, ref.id);
      if (item.isEmpty) return null;
  }
  if (_itemId.hasMatch(item)) {
    final items = await _entities(web, [item]);
    final e = items[item];
    if (e != null) {
      final n = _wikidataPerson(item, e, '');
      // what was pasted has to be what the role is: a town's article is not a speaker
      if (nodes.isEmpty && (family == PersonFamily.company) == n.human) {
        return null;
      }
      await _addWorks(web, [n], items);
      nodes.add(n);
      // the other way round: an item that names its Open Library or TMDB record
      if ((family == PersonFamily.book || family == PersonFamily.speaker) &&
          n.openLibrary.isNotEmpty &&
          ref.source != 'openlibrary') {
        final more = await _openLibraryPerson(web, n.openLibrary);
        if (more != null) nodes.add(more);
      } else if (family == PersonFamily.screen &&
          n.tmdb.isNotEmpty &&
          ref.source != 'tmdb' &&
          tmdb != null) {
        final more = await _tmdbPerson(web, tmdb.key, n.tmdb);
        if (more != null) nodes.add(more);
      }
    }
  }
  if (nodes.isEmpty) return null;
  // one person was named, so these are all them
  for (final n in nodes) {
    n._keys.add('ref:one');
  }
  final out = _merge(nodes, family);
  await _addBios(web, out, family);
  return out.first;
}
