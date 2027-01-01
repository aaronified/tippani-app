/// The cast lists the phone reads for itself, as the server reads them (internal/metadata/tmdb.go, tvdb.go,
/// igdb_cast.go, fandom_details.go, imdb.go), and how a list found is added to the one the phone holds.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../library/models.dart';
import 'lookup_http.dart';
import 'pictures.dart';
import 'json_read.dart';

/// The server's own cap on a fetched cast (maxCast).
const maxFoundCast = 20;

/// One credit a source listed. [image] is the performer's picture and [characterImage] the role's, both addresses.
class FoundCast {
  const FoundCast({
    this.character = '',
    this.actor = '',
    this.personId = '',
    this.image = '',
    this.characterImage = '',
  });

  final String character, actor, personId, image, characterImage;

  static FoundCast fromJson(Object? j) {
    final m = jsonMap(j);
    return FoundCast(
      character: _str(m['character']),
      actor: _str(m['actor']),
      personId: _str(m['person_id']),
      image: _str(m['image_url']),
      characterImage: _str(m['character_image_url']),
    );
  }

  /// The server's wire shape (metadata.CastMember), which its merge takes.
  Map<String, Object?> toJson() => {
    'character': character,
    'actor': actor,
    if (personId.isNotEmpty) 'person_id': personId,
    if (image.isNotEmpty) 'image_url': image,
    if (characterImage.isNotEmpty) 'character_image_url': characterImage,
  };
}

String _str(Object? v) => v is String ? v.trim() : '';
String _id(Object? v) => v is num && v > 0 ? '${v.toInt()}' : '';

/// The first [maxFoundCast] rows that name anybody.
List<FoundCast> _capped(Iterable<FoundCast> rows) => rows
    .where((c) => c.character.isNotEmpty || c.actor.isNotEmpty)
    .take(maxFoundCast)
    .toList();

const _tmdbImages = 'https://image.tmdb.org/t/p/original';

/// TMDB's credits: a film's `credits`, a show's `aggregate_credits` (the first role each actor played).
List<FoundCast> tmdbCast(Map<Object?, Object?> record, {required bool show}) {
  final list = jsonMaps(
    jsonMap(record[show ? 'aggregate_credits' : 'credits'])['cast'],
  );
  return _capped([
    for (final c in list)
      FoundCast(
        character: show
            ? _str(jsonMaps(c['roles']).firstOrNull?['character'])
            : _str(c['character']),
        actor: _str(c['name']),
        personId: _id(c['id']),
        image: _str(c['profile_path']).isEmpty
            ? ''
            : '$_tmdbImages${_str(c['profile_path'])}',
      ),
  ]);
}

/// The actors among a TheTVDB record's characters, with the role's own art where it has some.
List<FoundCast> tvdbCast(Object? characters) => _capped([
  for (final c in jsonMaps(characters))
    if (c['peopleType'] == 'Actor')
      FoundCast(
        character: _str(c['name']),
        actor: _str(c['personName']),
        personId: _id(c['peopleId']),
        image: _str(c['personImgURL']),
        characterImage: _str(c['image']),
      ),
]);

const _wikidata = 'https://www.wikidata.org/w/api.php';

Future<Map<Object?, Object?>> _askJson(
  LookupHttp http,
  String base,
  Map<String, String> query,
) async {
  final answer = await http.get(
    Uri.parse(base).replace(queryParameters: query),
  );
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  return jsonMap(answer.json);
}

/// Where Commons serves a file from, resized (the server's form).
String commonsFileUrl(String file) => file.isEmpty
    ? ''
    : 'https://commons.wikimedia.org/wiki/Special:FilePath/${Uri.encodeComponent(file)}?width=600';

Object? _claimValue(Map<Object?, Object?> statement) =>
    jsonMap(jsonMap(statement['mainsnak'])['datavalue'])['value'];

/// A game's voice cast from Wikidata, pinned by the IGDB [slug] it claims (P5794). Empty is an ordinary answer.
Future<List<FoundCast>> gameVoiceCast(LookupHttp http, String slug) async {
  if (slug.trim().isEmpty) return const [];
  final found = await _askJson(http, _wikidata, {
    'action': 'query',
    'list': 'search',
    'srsearch': 'haswbstatement:P5794=${slug.trim()}',
    'srlimit': '1',
    'format': 'json',
  });
  final hit = _str(
    jsonMaps(jsonMap(found['query'])['search']).firstOrNull?['title'],
  );
  if (!hit.startsWith('Q')) return const [];

  Future<Map<Object?, Object?>> entities(List<String> ids, String props) async {
    final out = <Object?, Object?>{};
    for (var at = 0; at < ids.length; at += 50) {
      final body = await _askJson(http, _wikidata, {
        'action': 'wbgetentities',
        'ids': ids.skip(at).take(50).join('|'),
        'props': props,
        if (props.contains('labels')) 'languages': 'en',
        'format': 'json',
      });
      out.addAll(jsonMap(body['entities']));
    }
    return out;
  }

  final game = jsonMap(
    jsonMap((await entities([hit], 'claims'))[hit])['claims'],
  );
  String entity(Map<Object?, Object?> s) => _str(jsonMap(_claimValue(s))['id']);
  final rows = <({String actor, String character, String role})>[];
  final seen = <String>{};
  void add(String actor, {String character = '', String role = ''}) {
    if (actor.isEmpty || !seen.add('$actor|$character|$role')) return;
    rows.add((actor: actor, character: character, role: role));
  }

  // the game's own voice actors, the character in a qualifier; then each of its characters' voice actors
  for (final s in jsonMaps(game['P725'])) {
    final named = jsonMaps(jsonMap(s['qualifiers'])['P4633']).firstOrNull;
    add(entity(s), character: _str(jsonMap(named?['datavalue'])['value']));
  }
  final roles = [
    for (final s in jsonMaps(game['P674']))
      if (entity(s).isNotEmpty) entity(s),
  ];
  if (roles.isNotEmpty) {
    final claims = await entities(roles, 'claims');
    for (final role in roles) {
      for (final s in jsonMaps(
        jsonMap(jsonMap(claims[role])['claims'])['P725'],
      )) {
        add(entity(s), role: role);
      }
    }
  }
  if (rows.isEmpty) return const [];
  final named = await entities(
    {
      for (final r in rows) ...[r.actor, if (r.role.isNotEmpty) r.role],
    }.toList(),
    'labels|claims',
  );
  String label(String id) =>
      _str(jsonMap(jsonMap(jsonMap(named[id])['labels'])['en'])['value']);
  String portrait(String id) {
    final p = jsonMaps(jsonMap(jsonMap(named[id])['claims'])['P18'])
        .firstOrNull;
    return p == null ? '' : commonsFileUrl(_str(_claimValue(p)));
  }

  return _capped([
    for (final r in rows)
      if (label(r.actor).isNotEmpty)
        FoundCast(
          character: r.character.isNotEmpty ? r.character : label(r.role),
          actor: label(r.actor),
          personId: r.actor,
          image: portrait(r.actor),
        ),
  ]);
}

const _characterCategories = ['Characters', 'Character', 'Playable characters'];

/// The characters a work's Fandom wiki files under a category, each with their own page's picture and no actor. A
/// request that fails lists nobody.
Future<List<FoundCast>> fandomCharacters(LookupHttp http, String wiki) async {
  final api = 'https://$wiki.fandom.com/api.php';
  var names = <String>[];
  for (final category in _characterCategories) {
    try {
      final body = await _askJson(http, api, {
        'action': 'query',
        'list': 'categorymembers',
        'cmtitle': 'Category:$category',
        'cmlimit': '$maxFoundCast',
        'cmtype': 'page',
        'format': 'json',
        'formatversion': '2',
      });
      names = [
        for (final m in jsonMaps(jsonMap(body['query'])['categorymembers']))
          if (_str(m['title']).isNotEmpty) _str(m['title']),
      ];
    } on LookupError {
      continue;
    }
    if (names.isNotEmpty) break;
  }
  if (names.isEmpty) return const [];
  final pictures = <String, String>{};
  try {
    final body = await _askJson(http, api, {
      'action': 'query',
      'prop': 'pageimages',
      'piprop': 'original',
      'pilimit': 'max',
      'titles': names.join('|'),
      'format': 'json',
      'formatversion': '2',
      'redirects': '1',
    });
    for (final p in jsonMaps(jsonMap(body['query'])['pages'])) {
      pictures[_str(p['title'])] = _str(jsonMap(p['original'])['source']);
    }
  } on LookupError {
    // the names still count without their pictures
  }
  return _capped([
    for (final n in names)
      FoundCast(character: n, characterImage: pictures[n] ?? ''),
  ]);
}

final _imdbId = RegExp(r'tt[0-9]{7,9}(?![0-9])');
final _nextData = RegExp(
  r'<script id="__NEXT_DATA__" type="application/json"[^>]*>(.*?)</script>',
  dotAll: true,
);

/// The title id in whatever was pasted, or '' when there is none. Only this goes into the address asked.
String imdbTitleId(String s) => _imdbId.firstMatch(s)?.group(0) ?? '';

/// The cast on an IMDb title page: one request, read from the data the page carries. Null when IMDb has no such title
/// or the page carries none.
Future<List<FoundCast>?> imdbCast(LookupHttp http, String id) async {
  final answer = await http.get(
    Uri.parse('https://www.imdb.com/title/$id/'),
    maxBytes: LookupHttp.maxPage,
  );
  if (answer.status == 404) return null;
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final data = _nextData.firstMatch(answer.text)?.group(1);
  if (data == null) return null;
  final Object? doc;
  try {
    doc = jsonDecode(data);
  } on FormatException {
    throw const LookupError(LookupFailure.unreadable);
  }
  final main = jsonMap(
    jsonMap(jsonMap(jsonMap(doc)['props'])['pageProps'])['mainColumnData'],
  );
  final seen = <String>{};
  return _capped([
    for (final edge in jsonMaps(jsonMap(main['cast'])['edges']))
      if (jsonMap(edge['node']) case final node)
        if (FoundCast(
              character: _str(
                jsonMaps(node['characters']).firstOrNull?['name'],
              ),
              actor: _str(jsonMap(jsonMap(node['name'])['nameText'])['text']),
              personId: _str(jsonMap(node['name'])['id']),
              image: _str(
                jsonMap(jsonMap(node['name'])['primaryImage'])['url'],
              ),
            )
            case final row)
          if (seen.add('${row.character}\u001f${row.actor}'.toLowerCase())) row,
  ]);
}

String _fold(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Whether two rows are the same credit.
String castPair(String character, String actor) =>
    '${_fold(character)}\u001f${_fold(actor)}';

/// [found] added to [held]. A row held stays as it is (the reader may have typed it), a pair already there is not
/// added twice, and only a picture's address it lacks is taken. Nothing is ever removed.
List<CastMember> addCast(List<CastMember> held, List<FoundCast> found) {
  final out = [...held];
  final at = {
    for (var i = 0; i < out.length; i++)
      castPair(out[i].character, out[i].actor): i,
  };
  for (final f in found) {
    final key = castPair(f.character, f.actor);
    final i = at[key];
    if (i == null) {
      at[key] = out.length;
      out.add(
        CastMember(
          character: f.character,
          actor: f.actor,
          actorImageUrl: f.image,
          characterImageUrl: f.characterImage,
        ),
      );
      continue;
    }
    final c = out[i];
    out[i] = c.copyWith(
      actorImageUrl: c.actorImage.isEmpty && c.actorImageUrl.isEmpty
          ? f.image
          : null,
      characterImageUrl: c.characterImage.isEmpty && c.characterImageUrl.isEmpty
          ? f.characterImage
          : null,
    );
  }
  return out;
}

/// Whether [cast] holds rows this phone looked up and the server has not given back: no id of the server's, and an
/// address a source gave.
bool lookedUpHere(List<CastMember> cast) => cast.any(
  (c) =>
      c.id == 0 &&
      (c.actorImageUrl.isNotEmpty || c.characterImageUrl.isNotEmpty),
);

/// The server's cast, with the pictures this phone found kept on the rows the server has none for: it downloads art
/// in its own time.
List<CastMember> keepFoundPictures(
  List<CastMember> theirs,
  List<CastMember> held,
) {
  final mine = {
    for (final c in held)
      if (c.actorImageUrl.isNotEmpty || c.characterImageUrl.isNotEmpty)
        castPair(c.character, c.actor): c,
  };
  return [
    for (final c in theirs)
      if (mine[castPair(c.character, c.actor)] case final h?)
        c.copyWith(
          actorImage: c.actorImage.isEmpty && h.actorImageUrl.isNotEmpty
              ? h.actorImage
              : null,
          actorImageUrl: c.actorImage.isEmpty ? h.actorImageUrl : null,
          characterImage:
              c.characterImage.isEmpty && h.characterImageUrl.isNotEmpty
              ? h.characterImage
              : null,
          characterImageUrl: c.characterImage.isEmpty
              ? h.characterImageUrl
              : null,
        )
      else
        c,
  ];
}

/// How long a cast's pictures are fetched for before the rest are left (the server's budget for a cast's art).
const castPictureBudget = Duration(seconds: 45);

/// The pictures [rows] name by address and have no file for, fetched four at a time and kept by [keep]. One that
/// cannot be had is left out.
Future<List<CastMember>> fetchCastPictures(
  LookupHttp http,
  List<CastMember> rows,
  Future<String> Function(Uint8List bytes, String fileName) keep,
) async {
  final out = [...rows];
  final kept = <String, String>{};
  final until = DateTime.now().add(castPictureBudget);
  Future<String> fetch(String url) async {
    // the list draws a face small: TMDB's small size serves it
    final small = url.replaceFirst('/t/p/original/', '/t/p/w185/');
    final have = kept[small];
    if (have != null) return have;
    final got = await fetchCatalogueImage(http, small, redirects: 4);
    if (got == null || got.$2 == 'svg') return '';
    return kept[small] = await keep(got.$1, 'face.${got.$2}');
  }

  final wanted = <Future<void> Function()>[
    for (var i = 0; i < out.length; i++) ...[
      if (out[i].actorImage.isEmpty && out[i].actorImageUrl.isNotEmpty)
        () async {
          final name = await fetch(out[i].actorImageUrl);
          if (name.isNotEmpty) out[i] = out[i].copyWith(actorImage: name);
        },
      if (out[i].characterImage.isEmpty && out[i].characterImageUrl.isNotEmpty)
        () async {
          final name = await fetch(out[i].characterImageUrl);
          if (name.isNotEmpty) out[i] = out[i].copyWith(characterImage: name);
        },
    ],
  ];
  for (var at = 0; at < wanted.length; at += 4) {
    if (DateTime.now().isAfter(until)) break;
    await Future.wait([for (final w in wanted.skip(at).take(4)) w()]);
  }
  return out;
}
