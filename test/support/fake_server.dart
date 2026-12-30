import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';

import 'png.dart';

/// A stand-in for a Tippani server, answering the routes the app calls the way the real one does
/// (`internal/httpapi`): capabilities, pairing, the device list, `/auth/me` and the admin log. State is
/// plain fields a test sets, and `requests` records what was asked, so a test can assert on the wire.
class FakeServer {
  FakeServer({this.admin = false, this.revision = 9});

  bool admin;
  int revision;

  /// What `/capabilities` names, so a test can have a server that has a feature and one that has not.
  final features = <String>[];

  /// The server's own version, as `/capabilities` says it. 3.6.2 has none of the features the Settings rows open.
  String version = '3.6.2';

  /// What `/capabilities` says as `min_app_version` (Tippani ADR-0979), or nothing when null, as an older server. Any
  /// value, so a test can send one that is not a version.
  Object? minAppVersion;

  /// A server as new as the app knows of: 3.22's version and revision, and every feature a Settings row opens (the
  /// Audiobookshelf gateway, the speech models, Grimmory, its files and KOReader's setup), so nothing is greyed out.
  void upToDate() {
    version = '3.22.0';
    revision = 32;
    for (final f in const [
      'abs-gateway',
      'speech-models',
      'grimmory-sync',
      'grimmory-files',
      'koreader-setup',
    ]) {
      if (!features.contains(f)) features.add(f);
    }
  }

  /// The words of the waiting quotes, by id: what `PATCH /import/staged/quotes/{id}` changes. The route answers as the
  /// real server does (the Tippani server's ADR-0937): 404 for an unknown id, 400 for nothing to change or no words
  /// left, 409 when the new words equal another waiting quote's.
  /// Every file `POST /import/auto` accepted, in order: what it was called, the importer named, and its text. The
  /// queue holds one batch per file, named by the file, as the real server does.
  final importUploads = <({String name, String as, String text})>[];

  final stagedWords = <int, Map<String, String>>{
    7: {'quote': 'It was the best of times.', 'note': '', 'translation': ''},
    8: {'quote': 'It was the worst of times.', 'note': '', 'translation': ''},
  };

  /// The one pairing code the server will accept, once.
  String? code = 'ABCD2345';
  String claimedToken = 'tok-1234';
  String username = 'alice';

  /// False after the web Settings unpaired this phone: every authenticated route answers 401.
  bool tokenValid = true;

  /// 429 on the claim route, as when it is rate limited.
  bool rateLimit = false;

  /// The id of the device whose token this is; the real server marks that row `current`.
  int currentId = 2;

  final devices = <Map<String, Object?>>[
    {
      'id': 1,
      'name': 'Old tablet',
      'created_at': '2026-10-01 10:00:00',
      'last_seen_at': '2026-11-01 09:00:00',
    },
    {
      'id': 2,
      'name': 'My Android phone',
      'created_at': '2026-11-06 09:00:00',
      'last_seen_at': '',
    },
  ];

  /// The log lines the server holds, newest first.
  final logLines = <Map<String, Object?>>[];

  /// Whether an engine is installed on the stand-in server, and whether its admin switched it on.
  bool translateInstalled = true;
  bool translateOn = false;

  final requests = <http.Request>[];

  // ---- KOReader (the server's KOReader routes): the devices, each one's shelf, and the plugin's setup ----------

  /// The KOReader devices the server has heard of. `shelf_count` is worked out from [koreaderShelves].
  final koreaderDevices = <Map<String, Object?>>[];

  /// The book ids on each device's shelf, by device id.
  final koreaderShelves = <int, List<int>>{};

  /// Books with no ebook in a library folder: putting one on a shelf answers 409, as the server does.
  final koreaderNoEbook = <int>{};

  /// What the setup answers for `steps`, and the code `POST /koreader/setup` hands out next.
  final koreaderSteps = <String, bool>{
    'paired': false,
    'connected': false,
    'progress_sent': false,
    'notes_sent': false,
  };
  String koreaderNextCode = 'KO-4821';
  int koreaderMinted = 0;

  /// Every `PUT /books/{id}/ratings` accepted, as `{id, book?, audio?}`: what a rating written from the phone sent. The
  /// route exists only while `ratings` is among [features], as on a server that holds ratings.
  final ratingWrites = <Map<String, Object?>>[];

  /// When set, a ratings write is refused with this message (409), as a server that cannot pass it on would.
  String? refuseRatings;

  // ---- the library routes (POST /books, /movies, /annotations, /dialogues, /quotes) --------------------

  /// What each create route has been given, in order, by route: `/books`, `/movies`, `/annotations`,
  /// `/dialogues`, `/quotes`. Each entry is the JSON body plus the id the fake gave it.
  final created = <String, List<Map<String, Object?>>>{};

  var _nextId = 100;

  /// The server's boards, as `GET /boards` lists them.
  final boards = <Map<String, Object?>>[];

  /// Every board edit and delete the server was sent.
  final boardWrites = <Map<String, Object?>>[];
  final boardDeletes = <Map<String, Object?>>[];

  /// A title the server refuses with a 400, as it does for a field it cannot take.
  String? refuseTitle;

  /// After this many successful creates the network drops (the next request throws), as when a phone
  /// leaves wifi half way. Null never drops.
  int? dropAfter;

  /// A create that answers 201 but with no id in it, as a proxy or a changed server might.
  bool omitId = false;

  /// Every create answers with this status instead (429, 500...), when set.
  int? failCreatesWith;

  // ---- reading and editing the library (GET lists, GET /books/{id}, PUT /{route}/{id}) -------------------

  /// Every PUT the fake accepted, in order: the route (`/annotations/101`) and the body it was given.
  final updated = <({String path, Map<String, Object?> body})>[];

  /// Every list read answers with this status instead (500...), when set.
  int? failReadsWith;

  /// When set, every change (POST, PUT, PATCH, DELETE) waits for it first: a server that takes the connection and
  /// never answers a write, so the app's own timeout is what ends it and the change is queued.
  Future<void>? writesWait;

  /// Every PUT answers with this status instead (400, 404...), when set.
  int? failUpdatesWith;

  /// Every DELETE of a work or quote the fake accepted, in order: the route (`/annotations/101`).
  final deleted = <String>[];

  /// Every DELETE of a work or quote answers with this status instead (409, 500...), when set.
  int? failDeletesWith;

  /// The account's preferences as `GET /auth/me` answers them. `PUT /auth/me/preferences` merges into it.
  final prefs = <String, Object?>{};

  /// Every `PUT /auth/me/preferences` body accepted, in order.
  final prefWrites = <Map<String, Object?>>[];

  /// Times the preferences were reset.
  int prefResets = 0;

  /// The avatar file name ('' for none), the password, and the last widget key made.
  String avatar = '';
  String password = 'oldpassword';
  String? widgetKeyAt;
  final notify = <String, Object?>{
    'pushover_user': '',
    'on_daily': false,
    'on_import': false,
    'on_fetch': false,
    'on_backup': false,
  };
  bool hasAppToken = false;
  int notifyTests = 0;

  /// The files `GET /locales` serves: code to `{keys, reserved}`.
  final localeFiles = <String, Map<String, Object?>>{};

  /// The reader's context rules: the global pair, and per work (`book/3`).
  final contextRules = <String, Map<String, int?>>{
    'global': {'before': null, 'after': null},
  };
  final contextWrites = <String>[];

  /// What `GET /review/daily` answers (the whole body).
  Map<String, Object?> reviewDaily = {'items': <Object?>[]};

  /// What `GET /review/practice` answers.
  Map<String, Object?> reviewPractice = {'items': <Object?>[]};

  /// What `GET /review/scores` answers.
  Map<String, Object?> reviewScores = {};

  /// Every `POST /review/answer` body taken, in order.
  final reviewAnswers = <Map<String, Object?>>[];

  /// Every `POST /review/seen` body taken.
  final reviewSeen = <Map<String, Object?>>[];

  /// How many times `DELETE /review/practice` was asked.
  int practiceResets = 0;

  /// While true, an answer cannot reach the server (the network went away).
  bool reviewOffline = false;

  /// A status the answer route refuses with (e.g. 404 for a quote that is gone), or null to take it.
  int? reviewAnswerRefusal;

  /// The server's tags: id, name, color, style, annotations, dialogues. `GET/POST /tags`, `PUT/DELETE /tags/{id}`,
  /// `POST /tags/merge`, with the real server's rules (a name is unique in any capitals: 409).
  final tags = <Map<String, Object?>>[];

  /// Every tag write the server took, as `PUT 3`, `DELETE 3`, `MERGE 3<-4,5`, `POST name`.
  final tagWrites = <String>[];

  /// The people the server knows, by kind ('author', 'actor', 'speaker'): rows of name, image_path, signature_path.
  /// `GET /people?kind=` lists one kind.
  final people = <String, List<Map<String, Object?>>>{};

  /// The characters the server knows (name, image_path). `GET /characters` lists them.
  final characterRows = <Map<String, Object?>>[];

  /// The full record of a person (`GET /people/id/{id}`), by id; `PUT /people/id/{id}` merges into it.
  final personDetails = <int, Map<String, Object?>>{};

  /// The full record of a character (`GET /characters/{id}`), by id.
  final characterDetails = <int, Map<String, Object?>>{};

  /// Every write to a person: the route (`PUT /people/id/3`) and what was sent.
  /// Every picture file uploaded for a person or a character: the route, the file name as sent, and the request body.
  final pictureUploads = <(String, String, List<int>)>[];
  final personWrites = <(String, Object?)>[];

  /// A picture fetched from an address (`image_url` on a person or a character) answers 502 with these words when set,
  /// as the server does when it cannot reach the address.
  String? refuseImageLink;

  /// The file name a picture fetched from an address is kept under; it is served from `/covers`.
  static const linkedPicture = 'linked0000000000.png';

  /// What the server's signature lookup finds: a data address of a picture, or null for none (`found: false`).
  String? signatureLookup;

  /// Every signature upload accepted: the multipart form as text, so a test can read the fields beside the file.
  final signatureUploads = <String>[];

  /// How many quotes on a work still name a character, by cast row id: leaving that work is refused (409) with the
  /// count until the request says what to do about them (`quotes=clear` or `quotes=replace&to=`).
  final quotesNamingCharacter = <int, int>{};

  /// Every write to a character: the route (`PUT /characters/7/image`) and what was sent.
  final characterWrites = <(String, Object?)>[];

  /// Every shelf change accepted (`PUT /books|movies/{id}/status`): the route, the id and the body.
  final statusWrites = <Map<String, Object?>>[];

  /// Set to make `POST /people/ensure` answer 400 with these words.
  String? refuseEnsure;

  /// How many times `GET /people` was asked.
  int peopleReads = 0;

  // ---- which person a shared name means (`person-choices`, the server's ADR-0995) --------------------------------

  /// The questions the server holds, by id, each as `GET /people/choices/{id}` answers it. One whose `person_id` is a
  /// person's stands on that record until it is answered.
  final choices = <int, Map<String, Object?>>{};

  /// What `POST /people/id/{id}/choices` asks afresh, by person id.
  final askable = <int, Map<String, Object?>>{};

  /// Every answer taken: the question, what was sent, and its `Idempotency-Key`.
  final choiceAnswers = <(int, Map<String, Object?>, String)>[];

  /// What the last people fetch job says it left for the reader to choose.
  int peopleToChoose = 0;

  /// A server that keeps these questions.
  void keepsChoices() {
    revision = 35;
    if (!features.contains('person-choices')) features.add('person-choices');
  }

  /// Questions asked about somebody already identified: answerable by id, listed nowhere and on no record.
  final quietChoices = <int>{};

  Map<String, Object?>? _standing(int personId) {
    if (!features.contains('person-choices')) return null;
    for (final q in choices.values) {
      if (q['person_id'] == personId && !quietChoices.contains(q['id'])) {
        return {
          'id': q['id'],
          'state': q['state'],
          'options': (q['options'] as List).length,
        };
      }
    }
    return null;
  }

  /// A question as the server says it: with whether its record holds anything (`filled`) and whether choosing writes
  /// over a biography or years (`replaces`).
  Map<String, Object?> _said(Map<String, Object?> q) {
    final record = personDetails[q['person_id']];
    bool has(String f) => '${record?[f] ?? ''}'.isNotEmpty;
    final facts = has('bio') || has('born') || has('died');
    final identified = has('source') && has('source_id');
    return {
      ...q,
      // set aside: answered by id, and on no list
      if (quietChoices.contains(q['id'])) 'state': 'asked',
      'filled':
          facts ||
          identified ||
          has('image_path') ||
          has('signature_path') ||
          has('links'),
      'replaces': facts && identified,
    };
  }

  http.Response? _choiceRoutes(http.Request r, String path) {
    final known = features.contains('person-choices');
    final job = RegExp(r'^/jobs/(\d+)$').firstMatch(path);
    if (r.method == 'POST' && path == '/jobs') {
      final body = jsonDecode(r.body) as Map;
      if (body['kind'] != 'people') return null;
      return _json({
        'job': {'id': 900, 'kind': 'people', 'state': 'queued'},
      }, 202);
    }
    if (r.method == 'GET' && job != null && job[1] == '900') {
      return _json({
        'job': {
          'id': 900,
          'kind': 'people',
          'state': 'succeeded',
          'counts': {if (peopleToChoose > 0) 'choose': peopleToChoose},
        },
      });
    }
    final ask = RegExp(r'^/people/id/(\d+)/choices$').firstMatch(path);
    final one = RegExp(r'^/people/choices/(\d+)(/answer)?$').firstMatch(path);
    if (ask == null && one == null && path != '/people/choices') return null;
    if (!known) return _json({'error': 'not found'}, 404);
    if (ask != null && r.method == 'POST') {
      final personId = int.parse(ask[1]!);
      final q = askable[personId];
      if (q == null) {
        return _json({
          'error': 'lookup failed \u2014 try again in a moment',
        }, 502);
      }
      final waiting = choices.values.any(
        (x) =>
            x['person_id'] == personId &&
            x['state'] == 'waiting' &&
            !quietChoices.contains(x['id']),
      );
      choices.removeWhere((_, x) => x['person_id'] == personId);
      choices[q['id'] as int] = q;
      if (!waiting && '${personDetails[personId]?['source_id'] ?? ''}' != '') {
        quietChoices.add(q['id'] as int);
      }
      return _json(_said(q));
    }
    if (path == '/people/choices') {
      final rows = [
        for (final q in choices.values)
          if (q['state'] == 'waiting' &&
              (q['options'] as List).isNotEmpty &&
              !quietChoices.contains(q['id']))
            {
              'id': q['id'],
              'name': q['name'],
              'kind': q['kind'],
              'person_id': q['person_id'],
              'options': (q['options'] as List).length,
              'work': (q['works'] as List).firstOrNull,
              'updated_at': '2026-12-20 10:00:00',
            },
      ];
      return _json({'choices': rows, 'count': rows.length});
    }
    final id = int.parse(one![1]!);
    final q = choices[id];
    if (q == null) return _json({'error': 'not found'}, 404);
    if (one[2] == null) return _json(_said(q));
    final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
    final said = [
      body['option'] != null,
      body['none'] == true,
      '${body['link'] ?? ''}'.isNotEmpty,
    ].where((x) => x).length;
    if (said != 1) {
      return _json({
        'error': 'answer with exactly one of option, none or link',
      }, 400);
    }
    final personId = q['person_id'];
    final record = personId is int ? personDetails[personId] : null;
    if (body['none'] == true) {
      choiceAnswers.add((id, body, r.headers['Idempotency-Key'] ?? ''));
      quietChoices.remove(id);
      choices[id] = {...q, 'state': 'none', 'options': <Object?>[]};
      return _json({'answered': 'none', 'person': record, 'changed': false});
    }
    Map<String, Object?> taken = const {};
    if (body['link'] != null) {
      final link = '${body['link']}';
      if (!RegExp(r'wikipedia\.org|wikidata\.org|openlibrary\.org|themoviedb')
          .hasMatch(link)) {
        return _json({
          'error': 'paste a Wikipedia, Wikidata, Open Library or TMDB link',
        }, 400);
      }
      if (link.contains('Nobody')) {
        return _json({'error': 'that link does not lead to a person'}, 400);
      }
    } else {
      final option = (q['options'] as List).cast<Map>().where(
        (o) => o['id'] == body['option'],
      );
      if (option.isEmpty) {
        return _json({
          'error': 'answer with exactly one of option, none or link',
        }, 400);
      }
      taken = Map<String, Object?>.from(option.first);
    }
    choiceAnswers.add((id, body, r.headers['Idempotency-Key'] ?? ''));
    choices.remove(id);
    if (record != null) {
      personDetails[personId as int] = {
        ...record,
        for (final f in const ['born', 'died'])
          if (taken[f] != null) f: taken[f],
        if (taken['about'] != null) 'bio': taken['about'],
        'source': 'wikidata',
        'source_id': 'Q${taken['id'] ?? 1}',
      };
    }
    return _json({
      'answered': body['link'] != null ? 'linked' : 'picked',
      'person': personId is int ? personDetails[personId] : null,
      'changed': true,
    });
  }

  /// The languages the server has starter proverbs in, and how many in each. `GET /quotes/starters` lists them.
  final starterLanguages = <String, int>{'Bengali': 12, 'English': 10};

  /// Every `POST /quotes/starters` accepted: the language and the board it was for.
  final starterSeeds = <Map<String, Object?>>[];

  /// The pictures uploaded to boards (`POST /boards/{id}/cover`), by board id.
  final boardPictures = <int, List<int>>{};

  /// The cover pictures the server holds, by file name. `GET /covers/{name}` serves them.
  final covers = <String, List<int>>{};

  /// Every `GET /covers/{name}` asked for, in order.
  final coverReads = <String>[];

  /// The same asks with their query, as sent (`0123456789abcdef.png?w=120`).
  final coverAsks = <String>[];

  /// How wide and tall each cover in [covers] is, for the ones a test made with [coverPicture]: what lets the fake
  /// answer `?w=` the way the server does.
  final coverSizes = <String, (int, int)>{};

  /// Puts a cover of [width] by [height] on the server as [name] (a real PNG that does not compress away) and returns its
  /// bytes.
  List<int> coverPicture(String name, int width, int height) {
    final png = noisePng(width, height, seed: name.hashCode);
    covers[name] = png;
    coverSizes[name] = (width, height);
    return png;
  }

  /// The width the server makes for `?w=` [raw] (Tippani ADR-0951): 120, 240 or 480, any other positive number rounded
  /// up to the next of them; null for the original (above 480, nought, below, not a number, absent).
  static int? _coverWidth(String? raw) {
    final n = int.tryParse(raw ?? '');
    if (n == null || n <= 0 || n > 480) return null;
    return const [120, 240, 480].firstWhere((w) => w >= n);
  }

  /// The small copy of cover [name] for `?w=` [raw], or null when the original is the answer: a server without
  /// `cover-thumbnails` ignores `w`, a width that is not one is the original, and a picture is never made larger.
  List<int>? _smallCover(String name, String? raw) {
    if (!features.contains('cover-thumbnails')) return null;
    // the server shrinks what the standard library reads: a WebP or an SVG is answered with the original
    if (!RegExp(r'\.(jpg|png|gif)$').hasMatch(name)) return null;
    final w = _coverWidth(raw);
    final size = coverSizes[name];
    if (w == null || size == null || size.$1 <= w) return null;
    return noisePng(w, (size.$2 * w / size.$1).round(), seed: name.hashCode);
  }

  /// Every cover upload accepted: the route (`/books/3/cover`) and the form body it came in.
  final coverUploads = <String>[];

  /// Cover reads and uploads answer with this status instead, when set.
  int? failCoversWith;

  /// The context the server stored, by kind and id (`annotation/3`): the answer to `GET /quotes/{kind}/{id}/context`.
  final contexts = <String, Map<String, Object?>>{};

  /// Every context read asked for, in order: the path with its query (`/quotes/annotation/3/context?before=4`).
  final contextReads = <String>[];

  /// A context read answers with this status instead, when set.
  int? failContextWith;

  /// The cast the server holds, by route and id (`/books/3`, `/movies/4`): `{character, actor}` rows.
  final casts = <String, List<Map<String, Object?>>>{};

  /// Every `GET /{books|movies}/{id}/cast` asked for, in order.
  final castReads = <String>[];

  /// A cast read answers with this status instead, when set.
  int? failCastWith;

  /// Every cast write the fake accepted, in order: the method and route (`POST /movies/4/cast`) and the body.
  final castWrites = <({String call, Map<String, Object?> body})>[];

  /// Whether a film already has a TheTVDB id (otherwise `POST /movies/{id}/cast/tvdb` needs one in its body, and
  /// answers 409 without), and the rows a TheTVDB / IMDb pull brings.
  bool tvdbPinned = true;
  List<Map<String, Object?>> tvdbCast = [];
  List<Map<String, Object?>> imdbCast = [];

  /// The candidates `POST /books/lookup` and `POST /movies/lookup` answer with, and every lookup asked, as
  /// `route body` (`/books/lookup {"title":...}`).
  List<Map<String, Object?>> bookCandidates = [];
  List<Map<String, Object?>> movieCandidates = [];
  final lookups = <String>[];

  /// A lookup answers 503 with this sentence instead, when set (no catalogue key configured on the server).
  String? lookupRefusal;

  http.Response? _lookup(http.Request r, String path) {
    if (r.method != 'POST' ||
        (path != '/books/lookup' && path != '/movies/lookup')) {
      return null;
    }
    lookups.add('$path ${r.body}');
    if (lookupRefusal != null) return _json({'error': lookupRefusal!}, 503);
    return _json({
      'candidates': path == '/books/lookup' ? bookCandidates : movieCandidates,
    });
  }

  http.Response? _castWrite(http.Request r, String path) {
    final add = RegExp(r'^(/books|/movies)/(\d+)/cast(/tvdb|/imdb)?$');
    final m = add.firstMatch(path);
    final one = RegExp(r'^/cast/(\d+)(/actor)?$').firstMatch(path);
    if (m == null && one == null) return null;
    final body = r.body.isEmpty
        ? <String, Object?>{}
        : Map<String, Object?>.from(jsonDecode(r.body) as Map);
    if (r.method == 'POST' && m != null) {
      final key = '${m[1]}/${m[2]}';
      final rows = casts.putIfAbsent(key, () => []);
      castWrites.add((call: 'POST $path', body: body));
      switch (m[3]) {
        case '/tvdb':
          if (!tvdbPinned && body['tvdb_id'] == null) {
            return _json({
              'error': 'this title has no TheTVDB id — set one, or use Look up to match it first',
            }, 409);
          }
          for (final x in tvdbCast) {
            rows.add({...x, 'id': _nextId++});
          }
          return _json({'added': tvdbCast.length, 'cast': rows});
        case '/imdb':
          if (!'${body['imdb']}'.contains('tt')) {
            return _json({
              'error': 'paste an IMDb title link or id (tt…)',
            }, 400);
          }
          for (final x in imdbCast) {
            rows.add({...x, 'id': _nextId++});
          }
          return _json({'added': imdbCast.length, 'cast': rows});
      }
      if ('${body['character'] ?? ''}'.trim().isEmpty) {
        return _json({'error': 'a cast row needs a character'}, 400);
      }
      if (m[1] == '/books' && '${body['actor'] ?? ''}'.isNotEmpty) {
        return _json({
          'error': 'a book has characters, not a cast — a novel has speakers',
        }, 400);
      }
      final row = {
        'id': _nextId++,
        'character': body['character'],
        'actor': body['actor'] ?? '',
      };
      rows.add(row);
      return _json(row, 201);
    }
    if (one != null) {
      final id = int.parse(one[1]!);
      for (final rows in casts.values) {
        final i = rows.indexWhere((x) => x['id'] == id);
        if (i < 0) continue;
        castWrites.add((call: '${r.method} $path', body: body));
        if (r.method == 'PUT') {
          rows[i] = {
            ...rows[i],
            'character': body['character'],
            'actor': body['actor'],
          };
          return _json(rows[i]);
        }
        if (r.method == 'DELETE' && one[2] != null) {
          rows[i] = {...rows[i], 'actor': ''};
          return http.Response('', 204);
        }
        if (r.method == 'DELETE') {
          rows.removeAt(i);
          return http.Response('', 204);
        }
      }
      return _json({'error': 'cast row not found'}, 404);
    }
    return null;
  }

  /// Puts a row on the server as if it had been made on the web, and returns its id. [path] is a create
  /// route (`/books`, `/annotations`...). The row is what the server's list would give back.
  int seed(String path, Map<String, Object?> fields, {int? id}) {
    id ??= _nextId++;
    created.putIfAbsent(path, () => []).add({...fields, 'id': id});
    return id;
  }

  /// Changes a row on the server directly, as an edit made on the web would.
  void edit(String path, int id, Map<String, Object?> fields) {
    final row = created[path]!.firstWhere((r) => r['id'] == id);
    row.addAll(fields);
  }

  /// Removes a row, as a delete on the web would.
  void remove(String path, int id) =>
      created[path]!.removeWhere((r) => r['id'] == id);

  /// The row now held for [id] on [path].
  Map<String, Object?> row(String path, int id) =>
      created[path]!.firstWhere((r) => r['id'] == id);

  static const _listKeys = {
    '/books': 'books',
    '/movies': 'movies',
    '/annotations': 'annotations',
    '/dialogues': 'dialogues',
    '/quotes': 'utterances',
  };

  /// True to behave as a server older than 1.15.0, which ignores `?id=` and answers the whole list.
  bool ignoreIdFilter = false;

  /// A list read. `?id=` narrows it to one row, as the server's `quote-by-id` does: there is no
  /// `GET /quotes/{id}`, so a single quote is asked for this way. `limit` (1 to 1000) and `offset` page it, newest first,
  /// as the server's `applyPaging` does; a bad one is a 400.
  http.Response _read(
    String path, [
    String? only,
    String? limit,
    String? offset,
  ]) {
    if (failReadsWith != null) {
      return _json({'error': 'try later'}, failReadsWith!);
    }
    var rows = [
      for (final r in created[path] ?? const <Map<String, Object?>>[])
        if (only == null || ignoreIdFilter || '${r['id']}' == only) r,
    ];
    if (limit != null || offset != null) {
      final l = limit == null ? null : int.tryParse(limit);
      final o = offset == null ? 0 : int.tryParse(offset);
      if ((limit != null && (l == null || l < 1 || l > 1000)) ||
          o == null ||
          o < 0) {
        return _json({'error': 'limit or offset out of range'}, 400);
      }
      // the server's order: the newest first
      rows = rows.reversed.skip(o).take(l ?? rows.length).toList();
    }
    return _json({_listKeys[path]!: rows});
  }

  // ---- the change feed (GET /sync/changes, Tippani ADR-0950) --------------------------------------------

  /// Offers the change feed: `incremental-sync` in the features and `incremental_sync` [protocol] in `/capabilities`.
  void offerChangeFeed({int protocol = 1}) {
    if (!features.contains('incremental-sync')) {
      features.add('incremental-sync');
    }
    syncProtocol = protocol;
  }

  /// What `/capabilities` says as `incremental_sync`, or nothing when null.
  int? syncProtocol;

  /// The reader's log epoch, as the server keeps it: a cursor from another epoch is answered with a reset. [restoreLibrary]
  /// changes it, as a restore of the server's backup does.
  String syncEpoch = 'a1b2c3d4';

  /// How far deletions have been pruned ([pruneDeletions]).
  int syncPruned = 0;

  int _seq = 0;

  /// The log: one entry per row, the last thing that happened to it (`book:3` to its number and whether it is gone).
  final _log = <String, ({int seq, bool gone})>{};

  /// Each row as the log last saw it, to find what changed since: a test edits [created] and [boards] directly, as the
  /// web would, and the log follows as the server's triggers do.
  var _seen = <String, String>{};

  /// Every `GET /sync/changes` asked, its query as sent.
  final feedReads = <String>[];

  /// The feed's pages answer with this status instead, from the [failFeedAfter]th page on (counting from 0), when set.
  int? failFeedWith;
  int failFeedAfter = 0;

  /// Whether the log is looked at again for every page of a run, so a row changed while the phone pages comes again
  /// later in the same run (as on the server). Off by default: a test of ten thousand rows looks once a run.
  bool rescanEachPage = false;

  /// The last `next` handed out with `more` true: the page after it continues a run.
  String? _continues;

  static const _feedKinds = {
    '/books': 'book',
    '/movies': 'movie',
    '/annotations': 'annotation',
    '/dialogues': 'dialogue',
    '/quotes': 'utterance',
  };

  /// Brings the log up to date with the rows as they are now.
  void scanChanges() {
    final now = <String, String>{};
    for (final MapEntry(key: route, value: kind) in _feedKinds.entries) {
      for (final r in created[route] ?? const <Map<String, Object?>>[]) {
        now['$kind:${r['id']}'] = jsonEncode(r);
      }
    }
    for (final b in boards) {
      now['board:${b['id']}'] = jsonEncode(b);
    }
    for (final MapEntry(:key, :value) in now.entries) {
      if (_seen[key] != value) _log[key] = (seq: ++_seq, gone: false);
    }
    for (final key in _seen.keys) {
      if (!now.containsKey(key)) _log[key] = (seq: ++_seq, gone: true);
    }
    _seen = now;
  }

  /// As a restore of the server's backup: a new epoch, so every cursor given out before is answered with a reset.
  void restoreLibrary() {
    syncEpoch = 'r${syncEpoch.hashCode.abs()}';
  }

  /// As the server's prune after its retention: every deletion in the log is dropped and the floor raised past them.
  void pruneDeletions() {
    scanChanges();
    final gone = [
      for (final e in _log.entries)
        if (e.value.gone) e,
    ];
    for (final e in gone) {
      _log.remove(e.key);
      if (e.value.seq > syncPruned) syncPruned = e.value.seq;
    }
  }

  http.Response _feed(http.Request r) {
    final q = r.url.queryParameters;
    feedReads.add(r.url.query);
    final page = feedReads.length - 1;
    if (failFeedWith != null && page >= failFeedAfter) {
      return _json({'error': 'try later'}, failFeedWith!);
    }
    var limit = 500;
    if (q.containsKey('limit')) {
      final l = int.tryParse(q['limit']!);
      if (l == null || l < 1 || l > 1000) {
        return _json({'error': 'limit must be 1 to 1000'}, 400);
      }
      limit = l;
    }
    final raw = (q['since'] ?? '').trim();
    final bootstrap = raw.isEmpty;
    var since = 0, floor = 0;
    if (!bootstrap) {
      final parts = raw.split('.');
      final a = parts.length == 4 ? int.tryParse(parts[2]) : null;
      final b = parts.length == 4 ? int.tryParse(parts[3]) : null;
      if (parts.length != 4 || parts[0] != '1' || a == null || b == null) {
        return _json({
          'error': 'since is not a cursor this server gave out',
        }, 400);
      }
      if (parts[1] != syncEpoch) {
        return _json({'reset': true, 'reason': 'restored'});
      }
      since = a;
      floor = b;
      if (syncPruned > (since > floor ? since : floor)) {
        return _json({'reset': true, 'reason': 'too old'});
      }
    }
    if (rescanEachPage || bootstrap || raw != _continues) scanChanges();
    final entries = [
      for (final e in _log.entries)
        if (e.value.seq > since) (e.key, e.value.seq, e.value.gone),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final more = entries.length > limit;
    final taken = more ? entries.sublist(0, limit) : entries;
    final next = taken.isEmpty ? since : taken.last.$2;
    final live = <String, List<int>>{};
    final deleted = <Map<String, Object?>>[];
    for (final (key, _, gone) in taken) {
      final kind = key.substring(0, key.indexOf(':'));
      final id = int.parse(key.substring(key.indexOf(':') + 1));
      if (gone) {
        if (!bootstrap) deleted.add({'kind': kind, 'id': id});
      } else {
        live.putIfAbsent(kind, () => []).add(id);
      }
    }
    List<Map<String, Object?>> rowsOf(String route, Iterable<int> ids) {
      final want = ids.toSet();
      return [
        for (final r in created[route] ?? const <Map<String, Object?>>[])
          if (want.contains(r['id'])) r,
      ];
    }

    final annotations = rowsOf('/annotations', live['annotation'] ?? []);
    final dialogues = rowsOf('/dialogues', live['dialogue'] ?? []);
    final utterances = rowsOf('/quotes', live['utterance'] ?? []);
    // a quote brings its work, and a standalone quote its board
    final books = rowsOf('/books', {
      ...?live['book'],
      for (final a in annotations)
        if (a['book_id'] is int) a['book_id'] as int,
    });
    final movies = rowsOf('/movies', {
      ...?live['movie'],
      for (final d in dialogues)
        if (d['movie_id'] is int) d['movie_id'] as int,
    });
    final boardIds = {
      ...?live['board'],
      for (final u in utterances)
        if (u['board_id'] is int && (u['board_id'] as int) > 0)
          u['board_id'] as int,
    };
    final cursor = '1.$syncEpoch.$next.$syncPruned';
    _continues = more ? cursor : null;
    return _json({
      'books': books,
      'movies': movies,
      'annotations': annotations,
      'dialogues': dialogues,
      'utterances': utterances,
      'boards': [
        for (final b in boards)
          if (boardIds.contains(b['id'])) b,
      ],
      'deleted': deleted,
      'next': cursor,
      'more': more,
      'reset': false,
    });
  }

  http.Response _update(String route, int id, Map body) {
    if (failUpdatesWith != null) {
      return _json({'error': 'refused'}, failUpdatesWith!);
    }
    final rows = created[route] ?? [];
    final i = rows.indexWhere((r) => r['id'] == id);
    if (i < 0) return _json({'error': 'not found'}, 404);
    if (route == '/movies' && '${body['source'] ?? ''}'.isNotEmpty) {
      // a source and its id re-sync the film from that supplier, as the server's PUT does
      updated.add((path: '$route/$id', body: Map<String, Object?>.from(body)));
      rows[i] = {
        ...rows[i],
        'linked': '${body['source']}:${body['source_id']}',
      };
      return _json(rows[i]);
    }
    final isWork = route == '/books' || route == '/movies';
    if (isWork && (body['title'] as String? ?? '').trim().isEmpty) {
      return _json({'error': 'title is required'}, 400);
    }
    if (!isWork && (body['quote'] as String? ?? '').isEmpty) {
      return _json({'error': 'quote or note is required'}, 400);
    }
    updated.add((path: '$route/$id', body: Map<String, Object?>.from(body)));
    final next = {...Map<String, Object?>.from(body), 'id': id};
    if (route == '/annotations') {
      // the server's rule for `audio` (its ADR-0943): absent or null keeps what is stored, {"clear": true} removes it
      final a = body['audio'];
      if (a == null) {
        if (rows[i]['audio'] != null) next['audio'] = rows[i]['audio'];
      } else if (a is Map && a['clear'] == true) {
        next.remove('audio');
      }
    }
    if (isWork) {
      // a cover change rides on the save, as on the server: clear_cover drops it, a link is fetched and kept
      final coverKey = route == '/books' ? 'cover_path' : 'poster_path';
      final url =
          '${next.remove(route == '/books' ? 'cover_url' : 'poster_url') ?? ''}';
      if (next.remove('clear_cover') == true) {
        next[coverKey] = '';
      } else if (url.isNotEmpty) {
        if (!RegExp(r'\.(png|jpe?g|webp|gif)$').hasMatch(url)) {
          return _json({
            'error': "couldn't fetch that cover image — check the URL points directly at a JPG/PNG/WebP/GIF under 10 MB",
          }, 502);
        }
        next[coverKey] = 'linked.png';
      }
    }
    rows[i] = next;
    return _json(rows[i]);
  }

  static const _createRoutes = {
    '/books',
    '/movies',
    '/annotations',
    '/dialogues',
    '/quotes',
  };

  static const _colors = [
    'yellow',
    'blue',
    'pink',
    'orange',
    'green',
    'purple',
  ];

  http.Response _create(String path, Map body) {
    final all = created.values.fold<int>(0, (n, l) => n + l.length);
    if (dropAfter != null && all >= dropAfter!) {
      throw const SocketException('the network went away');
    }
    if (failCreatesWith != null) {
      return _json({'error': 'try later'}, failCreatesWith!);
    }
    final rows = created.putIfAbsent(path, () => []);
    String? bad;
    if (path == '/books' || path == '/movies') {
      if ((body['title'] as String? ?? '').trim().isEmpty) {
        bad = 'title is required';
      }
      if (refuseTitle != null && body['title'] == refuseTitle) {
        bad = 'title is not acceptable';
      }
      if (path == '/movies' &&
          !const ['movie', 'show', 'game'].contains(body['media_type'])) {
        bad = "media_type must be 'movie', 'show' or 'game'";
      }
    } else {
      if (!_colors.contains(body['color'])) bad = 'color must be one of them';
      // `voice` is accepted only by a server that names it (revision 10 on), as the real one does; an older one answers
      // 400 to it, which is why the app sends it only when the feature is listed.
      if (![
        'manual',
        'ocr',
        if (features.contains('voice-source')) 'voice',
      ].contains(body['source'])) {
        bad = features.contains('voice-source')
            ? 'source must be manual, ocr or voice'
            : 'source must be manual or ocr';
      }
      if ((body['quote'] as String? ?? '').isEmpty) {
        bad = 'quote or note is required';
      }
      final parent = path == '/annotations'
          ? 'book_id'
          : path == '/dialogues'
          ? 'movie_id'
          : null;
      if (parent != null) {
        final owner = path == '/annotations' ? '/books' : '/movies';
        final known = (created[owner] ?? []).any(
          (b) => b['id'] == body[parent],
        );
        if (!known) {
          return _json({'error': 'work not found'}, 404);
        }
      }
    }
    if (bad != null) return _json({'error': bad}, 400);
    if (path != '/books' && path != '/movies') {
      final parent = body['book_id'] ?? body['movie_id'];
      for (final r in rows) {
        if (r['quote'] == body['quote'] &&
            (r['book_id'] ?? r['movie_id']) == parent) {
          return _json({'error': 'duplicate', 'existing': r}, 409);
        }
      }
    }
    final row = <String, Object?>{...body, 'id': _nextId++};
    rows.add(row);
    return omitId ? _json({'ok': true}, 201) : _json(row, 201);
  }

  /// The server's boards: `GET/POST /boards`, `PUT/DELETE /boards/{id}`. A board that holds quotes can only be
  /// deleted with `move_to`, as on the real server. Null when [path] is not a board route.
  http.Response? _tagRoute(http.Request r, String path) {
    int next() =>
        tags.fold<int>(0, (a, t) => (t['id'] as int) > a ? t['id'] as int : a) +
        1;
    bool clash(String name, int? except) => tags.any(
      (t) =>
          t['id'] != except &&
          (t['name'] as String).toLowerCase() == name.toLowerCase(),
    );
    if (path == '/tags/merge' && r.method == 'POST') {
      final body = jsonDecode(r.body) as Map;
      final keep = tags.where((t) => t['id'] == body['keep_id']).firstOrNull;
      if (keep == null) return _json({'error': 'not found'}, 404);
      final drops = [for (final d in body['drop_ids'] as List) d as int];
      tags.removeWhere((t) => drops.contains(t['id']));
      tagWrites.add('MERGE ${keep['id']}<-${drops.join(',')}');
      return _json({'tag': keep, 'moved': 0});
    }
    if (path == '/tags') {
      if (r.method == 'GET') return _json({'tags': tags});
      if (r.method == 'POST') {
        final body = jsonDecode(r.body) as Map;
        final name = (body['name'] as String? ?? '').trim();
        if (name.isEmpty) return _json({'error': 'name is required'}, 400);
        if (clash(name, null)) {
          return _json({'error': 'tag already exists'}, 409);
        }
        final row = <String, Object?>{
          'id': next(),
          'name': name,
          'color': body['color'] ?? 'yellow',
          'style': 'sticker',
          'annotations': 0,
          'dialogues': 0,
        };
        tags.add(row);
        tagWrites.add('POST $name');
        return _json(row, 201);
      }
    }
    final one = RegExp(r'^/tags/(\d+)$').firstMatch(path);
    if (one == null) return null;
    final id = int.parse(one[1]!);
    final i = tags.indexWhere((t) => t['id'] == id);
    if (i < 0) return _json({'error': 'tag not found'}, 404);
    if (r.method == 'PUT') {
      final body = jsonDecode(r.body) as Map;
      final name = (body['name'] as String? ?? '').trim();
      if (clash(name, id)) return _json({'error': 'tag already exists'}, 409);
      tags[i] = {
        ...tags[i],
        'name': name,
        'color': body['color'],
        'style': body['style'],
      };
      tagWrites.add('PUT $id');
      return _json(tags[i]);
    }
    if (r.method == 'DELETE') {
      tags.removeAt(i);
      tagWrites.add('DELETE $id');
      return _json({'ok': true});
    }
    return null;
  }

  http.Response? _boardRoute(http.Request r, String path) {
    if (path == '/boards') {
      if (r.method == 'GET') {
        return _json({'boards': boards, 'total': 0});
      }
      if (r.method == 'POST') {
        final body = jsonDecode(r.body) as Map;
        final name = (body['name'] as String? ?? '').trim();
        if (name.isEmpty) return _json({'error': 'name is required'}, 400);
        if (boards.any(
          (b) => (b['name'] as String).toLowerCase() == name.toLowerCase(),
        )) {
          return _json({'error': 'a board called that already exists'}, 409);
        }
        final row = <String, Object?>{
          'id': _nextId++,
          'name': name,
          'description': '',
          'color': (body['color'] as String?)?.isNotEmpty == true
              ? body['color']
              : 'yellow',
          'image_path': '',
          'hidden': false,
          'pos': boards.length,
          'quotes': 0,
          'kind': 'plain',
          'languages': <String>[],
          'text_order': '',
        };
        boards.add(row);
        return _json(row, 201);
      }
    }
    final pic = RegExp(r'^/boards/(\d+)/cover$').firstMatch(path);
    if (pic != null && r.method == 'POST') {
      final id = int.parse(pic[1]!);
      final i = boards.indexWhere((b) => b['id'] == id);
      if (i < 0) return _json({'error': 'board not found'}, 404);
      boardPictures[id] = r.bodyBytes;
      final name = '${id.toRadixString(16).padLeft(16, '0')}.png';
      boards[i] = {...boards[i], 'image_path': name};
      return _json({'id': id, 'image_path': name, 'path': name});
    }
    final one = RegExp(r'^/boards/(\d+)$').firstMatch(path);
    if (one == null) return null;
    final id = int.parse(one[1]!);
    final i = boards.indexWhere((b) => b['id'] == id);
    if (i < 0) return _json({'error': 'board not found'}, 404);
    if (r.method == 'PUT') {
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      boardWrites.add({...body, 'id': id});
      boards[i] = {...boards[i], ...body};
      return http.Response('', 204);
    }
    if (r.method == 'DELETE') {
      final held = (created['/quotes'] ?? []).where((q) => q['board_id'] == id);
      Map? body;
      if (r.body.isNotEmpty) body = jsonDecode(r.body) as Map;
      final moveTo = body?['move_to'];
      if (held.isNotEmpty) {
        if (moveTo is! int ||
            moveTo == id ||
            !boards.any((b) => b['id'] == moveTo)) {
          return _json({'error': 'say where its quotes go (move_to)'}, 400);
        }
        for (final q in held.toList()) {
          q['board_id'] = moveTo;
        }
      }
      boards.removeAt(i);
      boardDeletes.add({'id': id, 'move_to': moveTo});
      return http.Response('', 204);
    }
    return null;
  }

  // ---- moving a standalone quote onto a work (`POST /quotes/{id}/attach`, Tippani ADR-0996) ---------------

  /// The `Idempotency-Key` of every attach asked, in order.
  final attachKeys = <String>[];

  /// The answer of each key that moved a quote, so the same request sent twice is answered twice and done once.
  final _attached = <String, Map<String, Object?>>{};

  /// This many moves are made and their answers never arrive: the connection drops after the server has done it.
  int loseAttachAnswers = 0;

  /// As a day passing: the real server no longer remembers the keys it was sent.
  void forgetAttachKeys() => _attached.clear();

  /// The move the real server makes, with only as much of its mapping as tells a test whose note it is reading: the
  /// occasion and the place go to the note. Null when [path] is not the route, or the server is too old to have it.
  http.Response? _attachRoute(http.Request r, String path) {
    final m = RegExp(r'^/quotes/(\d+)/attach$').firstMatch(path);
    if (m == null || r.method != 'POST' || !features.contains('quote-attach')) {
      return null;
    }
    final key = r.headers['Idempotency-Key'] ?? '';
    attachKeys.add(key);
    final before = _attached[key];
    if (before != null) return _json(before);
    final id = int.parse(m[1]!);
    final loose = created['/quotes'] ?? [];
    final q = loose.where((x) => x['id'] == id).firstOrNull;
    if (q == null) return _json({'error': 'quote not found'}, 404);
    final body = jsonDecode(r.body) as Map;
    final book = body['book_id'] != null;
    final workId = body[book ? 'book_id' : 'movie_id'];
    final work = (created[book ? '/books' : '/movies'] ?? [])
        .where((x) => x['id'] == workId)
        .firstOrNull;
    if (work == null) {
      return _json({'error': '${book ? 'book' : 'movie'} not found'}, 404);
    }
    final said = {
      'kind': book ? 'book' : 'movie',
      'id': workId,
      'title': work['title'],
    };
    final route = book ? '/annotations' : '/dialogues';
    final same = (created[route] ?? [])
        .where(
          (x) =>
              x[book ? 'book_id' : 'movie_id'] == workId &&
              '${x['quote']}'.toLowerCase() == '${q['quote']}'.toLowerCase(),
        )
        .firstOrNull;
    if (same != null) {
      return _json({
        'error': '${work['title']} already has this quote',
        'work': said,
        'existing': same,
      }, 409);
    }
    final note = [
      q['note'],
      q['occasion'],
      q['place'],
      q['medium'],
    ].where((v) => v != null && '$v'.isNotEmpty).join(' ');
    final row = <String, Object?>{
      for (final k in const [
        'quote',
        'translation',
        'language',
        'color',
        'favorite',
        'tags',
        'noted_at',
        'source',
      ])
        k: ?q[k],
      book ? 'book_id' : 'movie_id': workId,
      'character': '',
      'note': note,
      'id': _nextId++,
    };
    loose.remove(q);
    created.putIfAbsent(route, () => []).add(row);
    final kind = book ? 'annotation' : 'dialogue';
    final answer = <String, Object?>{
      'kind': kind,
      'id': row['id'],
      'work': said,
      kind: row,
    };
    if (key.isNotEmpty) _attached[key] = answer;
    if (loseAttachAnswers > 0) {
      loseAttachAnswers--;
      throw const SocketException('the answer was lost');
    }
    return _json(answer);
  }

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  bool _authed(http.Request r) =>
      tokenValid && r.headers['Authorization'] == 'Bearer $claimedToken';

  /// Routes a test adds for itself: return null to let the server answer as usual.
  Future<http.Response?> Function(http.Request request, String path)? extra;

  /// A JSON answer, for an [extra] hook.
  http.Response json(Object body, [int status = 200]) => _json(body, status);

  /// True for a server that cannot be reached at all: every request after the pairing fails as a dropped
  /// network does.
  bool unreachable = false;

  /// What the bin holds: `GET /trash`, and `POST /trash/{id}/restore` takes one out.
  final trash = <Map<String, Object?>>[];

  /// The server's anthologies, as `GET /anthologies` lists them, and what `GET /anthologies/{id}` says of each
  /// (`entries`, `sections`).
  final anthologies = <Map<String, Object?>>[];
  final anthologyEntries = <int, List<Map<String, Object?>>>{};

  /// When set, an anthology read waits for it before the server answers: a slow server (a Completer never
  /// completed is one that never answers, and the client's own timeout is what ends the wait).
  Future<void>? anthologiesWait;

  /// When set, every read except the pairing's own (`/capabilities`, `/auth/me`) waits for it first: a slow server
  /// (a Completer never completed is one that never answers, and the client's own timeout ends the wait).
  Future<void>? readsWait;

  /// When set, every read except the pairing's own is refused with this status (after [readsWait]): a server that
  /// answers, and answers an error.
  int? refuseReadsWith;

  /// The route asked for: what follows the last `api` segment. The reader's own address comes before it and may have
  /// "api" in it (`/apps/api-gateway`).
  static String _route(Uri url) =>
      url.path.replaceFirst(RegExp(r'^.*/api(?=/|$)'), '');

  Future<http.Response> handle(http.Request r) async {
    requests.add(r);
    if (unreachable) throw const SocketException('the network went away');
    final path = _route(r.url);
    // slow, silent or refusing, whatever answers: before a test's own routes, so they are slow too
    if (_authed(r) && path != '/capabilities' && path != '/auth/me') {
      if (r.method != 'GET') await writesWait;
      if (r.method == 'GET') {
        await readsWait;
        final status = refuseReadsWith;
        if (status != null) return _json({'error': 'broken'}, status);
      }
    }
    final hooked = await extra?.call(r, path);
    if (hooked != null) return hooked;
    if (r.method == 'GET' && path == '/capabilities') {
      return _json({
        'version': version,
        'api_revision': revision,
        'min_client_revision': 1,
        'features': features,
        'incremental_sync': ?syncProtocol,
        'min_app_version': ?minAppVersion,
      });
    }
    if (r.method == 'POST' && path == '/auth/devices/claim') {
      if (rateLimit) {
        return _json({'error': 'too many attempts, try again shortly'}, 429);
      }
      final body = jsonDecode(r.body) as Map;
      if (code == null || body['code'] != code) {
        return _json({'error': 'invalid or expired pairing code'}, 401);
      }
      code = null;
      currentId = 3;
      devices.add({
        'id': 3,
        'name': body['name'],
        'created_at': '2026-11-06 12:00:00',
        'last_seen_at': '',
      });
      return _json({'token': claimedToken, 'username': username}, 201);
    }
    if (!_authed(r)) return _json({'error': 'not logged in'}, 401);
    final asked = _choiceRoutes(r, path);
    if (asked != null) return asked;
    final attach = _attachRoute(r, path);
    if (attach != null) return attach;
    if (r.method == 'POST' && path == '/import/auto') {
      final form = utf8.decode(r.bodyBytes, allowMalformed: true);
      String? field(String name) => RegExp(
        'name="$name"\\r?\\n\\r?\\n(.*?)\\r?\\n--',
        dotAll: true,
      ).firstMatch(form)?.group(1);
      final name = RegExp('filename="([^"]*)"').firstMatch(form)?.group(1);
      if (name == null) {
        return _json({'error': 'multipart "file" field required'}, 400);
      }
      // the file's text: from the blank line after its headers to the next boundary (the first line of the body)
      final boundary = form.split('\r\n').first;
      final at = form.indexOf('name="file"');
      final start = at < 0 ? -1 : form.indexOf('\r\n\r\n', at);
      final end = start < 0 ? -1 : form.indexOf('\r\n$boundary', start + 4);
      final text = start < 0
          ? ''
          : form.substring(start + 4, end < 0 ? form.length : end);
      importUploads.add((name: name, as: field('as') ?? '', text: text));
      return _json({
        'job': {'id': importUploads.length},
      }, 202);
    }
    final importJob = RegExp(r'^/jobs/(\d+)(/result)?$').firstMatch(path);
    if (importJob != null && r.method == 'GET') {
      final id = int.parse(importJob.group(1)!);
      if (id < 1 || id > importUploads.length) {
        return _json({'error': 'not found'}, 404);
      }
      if (importJob.group(2) == null) {
        return _json({
          'job': {'id': id, 'state': 'succeeded', 'done': 1, 'total': 1},
        });
      }
      return _json({
        'result': {
          'status': 200,
          'body': {
            'source': 'md',
            'batch_id': id,
            'staged': 1,
            'pending': importUploads.length,
            'works': [<String, Object?>{}],
          },
        },
      });
    }
    if (r.method == 'GET' && path == '/import/staged') {
      return _json({
        'pending': importUploads.length,
        'total': importUploads.length,
        'batches': [
          for (var i = 0; i < importUploads.length; i++)
            {
              'id': i + 1,
              'source': 'md',
              'filename': importUploads[i].name,
              'created_at': '2026-11-27 09:00:00',
              'works': 1,
              'quotes': 1,
            },
        ],
        'works': <Object?>[],
        'quotes': <Object?>[],
      });
    }
    final stagedText = RegExp(r'^/import/staged/quotes/(\d+)$')
        .firstMatch(path);
    if (stagedText != null && r.method == 'PATCH') {
      final row = stagedWords[int.parse(stagedText.group(1)!)];
      if (row == null) {
        return _json({'error': 'no matching staged quote'}, 404);
      }
      final body = jsonDecode(r.body);
      const keys = ['quote', 'note', 'translation'];
      if (body is! Map || !keys.any(body.containsKey)) {
        return _json({
          'error': 'nothing to change: send quote, note or translation',
        }, 400);
      }
      final next = {...row};
      for (final k in keys) {
        if (!body.containsKey(k)) continue;
        if (body[k] is! String) return _json({'error': '$k must be text'}, 400);
        next[k] = (body[k] as String).trim();
      }
      if (next['quote']!.isEmpty && next['note']!.isEmpty) {
        return _json({
          'error': 'a quote needs words: keep the quote or a note',
        }, 400);
      }
      final clash = stagedWords.entries.any(
        (e) =>
            e.value != row &&
            e.value['quote']!.toLowerCase() == next['quote']!.toLowerCase(),
      );
      if (clash) {
        return _json({
          'error': 'another quote waiting in this work already has those words',
        }, 409);
      }
      row.addAll(next);
      return _json({'updated': 1});
    }
    if (r.method == 'GET' && path.startsWith('/anthologies')) {
      await anthologiesWait;
      if (path == '/anthologies') return _json({'anthologies': anthologies});
      final id = int.tryParse(path.substring('/anthologies/'.length));
      final row = anthologies.where((a) => a['id'] == id).firstOrNull;
      if (row == null) return _json({'error': 'not found'}, 404);
      return _json({
        'anthology': row,
        'entries': anthologyEntries[id] ?? <Object?>[],
        'sections': <Object?>[],
      });
    }
    final ctx = RegExp(
      r'^/quotes/(annotation|dialogue|utterance)/(\d+)/context$',
    ).firstMatch(path);
    if (r.method == 'GET' && ctx != null) {
      contextReads.add(r.url.hasQuery ? '$path?${r.url.query}' : path);
      if (failContextWith != null) {
        return _json({'error': 'try later'}, failContextWith!);
      }
      final c = contexts['${ctx[1]}/${ctx[2]}'];
      return c == null
          ? _json({'error': 'this quote has no context'}, 404)
          : _json(c);
    }
    final lookup = _lookup(r, path);
    if (lookup != null) return lookup;
    final castWrite = _castWrite(r, path);
    if (castWrite != null) return castWrite;
    final castRoute = RegExp(r'^(/books|/movies)/(\d+)/cast$').firstMatch(path);
    if (r.method == 'GET' && castRoute != null) {
      castReads.add('${castRoute[1]}/${castRoute[2]}');
      if (failCastWith != null) {
        return _json({'error': 'try later'}, failCastWith!);
      }
      return _json({
        'actor_role': 'actor',
        'cast': casts['${castRoute[1]}/${castRoute[2]}'] ?? [],
      });
    }
    if (path == '/quotes/starters') {
      if (r.method == 'GET') {
        return _json({
          'languages': [
            for (final e in starterLanguages.entries)
              {'language': e.key, 'count': e.value},
          ],
        });
      }
      final body = jsonDecode(r.body) as Map;
      if (!starterLanguages.containsKey(body['language'])) {
        return _json({
          'error': 'no starter proverbs for ${body['language']}',
        }, 400);
      }
      starterSeeds.add(Map<String, Object?>.from(body));
      return _json({
        'language': body['language'],
        'added': starterLanguages[body['language']],
        'skipped': 0,
      });
    }
    if (path.startsWith('/review/')) {
      if (r.method == 'GET' && path == '/review/daily') {
        return _json(reviewDaily);
      }
      if (r.method == 'GET' && path == '/review/practice') {
        return _json(reviewPractice);
      }
      if (r.method == 'GET' && path == '/review/scores') {
        return _json(reviewScores);
      }
      if (r.method == 'DELETE' && path == '/review/practice') {
        practiceResets++;
        return _json({'ok': true});
      }
      if (r.method == 'POST' && path == '/review/seen') {
        reviewSeen.add(Map<String, Object?>.from(jsonDecode(r.body) as Map));
        return _json({'ok': true});
      }
      if (r.method == 'POST' && path == '/review/answer') {
        if (reviewOffline) {
          throw const SocketException('the network went away');
        }
        if (reviewAnswerRefusal != null) {
          return _json({'error': 'refused'}, reviewAnswerRefusal!);
        }
        final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
        reviewAnswers.add(body);
        final attempt = body['attempt'];
        return _json({
          'ok': true,
          'result': attempt == null
              ? body['result']
              : (attempt == 'woods' ? 'got' : 'forgot'),
          if (attempt != null) 'answer': 'woods',
          'mode': body['mode'],
          'answered': reviewAnswers.length,
          'got': 0,
          'forgot': 0,
          if (body['mode'] == 'daily') 'remaining': 0,
        });
      }
    }
    if (r.method == 'GET' && path == '/characters/search') {
      final q = (r.url.queryParameters['q'] ?? '').toLowerCase();
      return _json({
        'characters': [
          for (final c in characterRows)
            if ('${c['name']}'.toLowerCase().contains(q))
              {'id': c['id'], 'name': c['name'], 'works': 0},
        ],
      });
    }
    if (r.method == 'POST' &&
        path == '/people/ensure' &&
        refuseEnsure != null) {
      return _json({'error': refuseEnsure}, 400);
    }
    if (r.method == 'POST' && path == '/people/ensure') {
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      personWrites.add(('POST /people/ensure', body));
      final id = 100 + personDetails.length;
      final kind = '${body['kind']}';
      personDetails[id] = {
        'id': id,
        'name': body['name'],
        'kinds': [kind],
        'aliases': [],
        'credits': [],
        'roles': [],
        'lines': [],
      };
      (people[kind] ??= []).add({
        'id': id,
        'name': body['name'],
        'image_path': '',
        'signature_path': '',
      });
      return _json(personDetails[id]!);
    }
    if (r.method == 'POST' && path == '/characters') {
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      personWrites.add(('POST /characters', body));
      final id = 200 + characterDetails.length;
      characterDetails[id] = {
        'id': id,
        'name': body['name'],
        'description': '',
        'image_path': '',
        'aliases': [],
        'appearances': [],
        'lines': [],
      };
      characterRows.add({'id': id, 'name': body['name'], 'image_path': ''});
      return _json(characterDetails[id]!, 201);
    }
    if (r.method == 'GET' && path == '/people') {
      peopleReads++;
      return _json({'people': people[r.url.queryParameters['kind']] ?? []});
    }
    final pictureRoute = RegExp(
      r'^/(?:people/id/(\d+)/portrait|characters/(\d+)/image/upload)$',
    ).firstMatch(path);
    if (pictureRoute != null && r.method == 'POST') {
      // a picture the reader chose or framed: the route, the file's name as sent, and its bytes
      final raw = utf8.decode(r.bodyBytes, allowMalformed: true);
      final name = RegExp(r'filename="([^"]*)"').firstMatch(raw)?[1] ?? '';
      pictureUploads.add((path, name, r.bodyBytes));
      return _json({'image_path': linkedPicture});
    }
    final person = RegExp(r'^/people/id/(\d+)(/.*)?$').firstMatch(path);
    if (person != null) {
      final id = int.parse(person[1]!);
      final row = personDetails[id];
      if (row == null) return _json({'error': 'not found'}, 404);
      final standing = _standing(id);
      if (r.method == 'GET' && person[2] == null && standing != null) {
        return _json({...row, 'choice': standing});
      }
      if (r.method == 'GET' && person[2] == null) return _json(row);
      // a name that is being asked about is filled from nowhere until it is answered
      if (r.method == 'POST' && person[2] == '/fetch' && standing != null) {
        personWrites.add(('POST $path', 0));
        return _json({
          'person': row,
          'links': <String, Object?>{},
          'choice': standing,
        });
      }
      if (r.method == 'PUT' && person[2] == null) {
        final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
        personWrites.add(('PUT $path', body));
        if (body['image_url'] != null && refuseImageLink != null) {
          return _json({'error': refuseImageLink}, 502);
        }
        personDetails[id] = {
          ...row,
          for (final e in body.entries)
            if (e.key == 'image_url')
              'image_path': linkedPicture
            else if (e.key == 'clear_image')
              'image_path': ''
            else if (e.key == 'clear_signature')
              'signature_path': ''
            else
              e.key: e.value,
        };
        for (final rows in people.values) {
          for (final r in rows) {
            if (r['id'] == id) {
              r['image_path'] = personDetails[id]!['image_path'];
            }
          }
        }
        return _json(personDetails[id]!);
      }
      if (r.method == 'POST' && person[2] == '/signature/fetch') {
        personWrites.add(('POST $path', 0));
        if (standing != null) {
          return _json({'found': false, 'choice': standing});
        }
        return _json(
          signatureLookup == null
              ? {'found': false}
              : {'found': true, 'image': signatureLookup},
        );
      }
      if (r.method == 'POST' && person[2] == '/signature') {
        signatureUploads.add(utf8.decode(r.bodyBytes, allowMalformed: true));
        personDetails[id] = {...row, 'signature_path': 'sig0000000000.png'};
      }
      personWrites.add(('${r.method} $path', r.bodyBytes.length));
      return _json(row);
    }
    final characterImage = RegExp(r'^/characters/(\d+)/image$')
        .firstMatch(path);
    if (r.method == 'PUT' && characterImage != null) {
      final id = int.parse(characterImage[1]!);
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      characterWrites.add(('PUT $path', body));
      if (body['image_url'] != null && refuseImageLink != null) {
        return _json({'error': refuseImageLink}, 502);
      }
      final row = characterDetails[id];
      if (row == null) return _json({'error': 'not found'}, 404);
      var path0 = body['image_url'] != null ? linkedPicture : '';
      if (body['cast_id'] != null) {
        final from = (row['appearances'] as List).cast<Map>().where(
          (a) => a['cast_id'] == body['cast_id'],
        );
        if (from.isEmpty) return _json({'error': 'cast row not found'}, 404);
        path0 = '${from.first['image']}';
      }
      row['image_path'] = path0;
      for (final c in characterRows) {
        if (c['id'] == id) c['image_path'] = path0;
      }
      return _json({'image_path': path0});
    }
    final characterWork = RegExp(r'^/characters/(\d+)/works(?:/(\d+))?$')
        .firstMatch(path);
    if (characterWork != null) {
      final id = int.parse(characterWork[1]!);
      final row = characterDetails[id];
      if (row == null) return _json({'error': 'not found'}, 404);
      final appearances = (row['appearances'] as List).cast<Map>();
      if (r.method == 'POST') {
        final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
        characterWrites.add(('POST $path', body));
        final kind = body['kind'];
        final workId = body['work_id'];
        if (appearances.any(
          (a) => a['kind'] == kind && a['work_id'] == workId,
        )) {
          return _json({
            'error': 'this character is already on that work',
          }, 409);
        }
        final title = (created[kind == 'book' ? '/books' : '/movies'] ?? [])
            .firstWhere((w) => w['id'] == workId)['title'];
        row['appearances'] = <Map<String, Object?>>[
          ...appearances.cast<Map<String, Object?>>(),
          {
            'cast_id': 100 + appearances.length,
            'kind': kind,
            'work_id': workId,
            'work_title': title,
            'character': row['name'],
            'actor': body['actor'] ?? '',
            'image': '',
          },
        ];
        return _json({'ok': true}, 201);
      }
      if (r.method == 'DELETE' && characterWork[2] != null) {
        final cast = int.parse(characterWork[2]!);
        characterWrites.add((
          'DELETE $path',
          r.url.hasQuery ? r.url.query : '',
        ));
        final mode = r.url.queryParameters['quotes'];
        final named = quotesNamingCharacter[cast] ?? 0;
        if (named > 0 && mode == null) {
          return _json({
            'error': 'quotes on this work still name this character',
            'quotes': named,
          }, 409);
        }
        if (mode == 'replace' && (r.url.queryParameters['to'] ?? '').isEmpty) {
          return _json({
            'error': 'replacing needs a name to replace with',
          }, 400);
        }
        row['appearances'] = <Map<String, Object?>>[
          for (final a in appearances.cast<Map<String, Object?>>())
            if (a['cast_id'] != cast) a,
        ];
        return _json({'quotes': named});
      }
    }
    final character = RegExp(r'^/characters/(\d+)$').firstMatch(path);
    if (r.method == 'GET' && character != null) {
      final row = characterDetails[int.parse(character[1]!)];
      return row == null ? _json({'error': 'not found'}, 404) : _json(row);
    }
    if (r.method == 'GET' && path == '/characters') {
      return _json({'characters': characterRows});
    }
    final cover = RegExp(r'^/covers/([^/]+)$').firstMatch(path);
    if (r.method == 'GET' && cover != null) {
      coverReads.add(cover[1]!);
      coverAsks.add(r.url.hasQuery ? '${cover[1]}?${r.url.query}' : cover[1]!);
      if (failCoversWith != null) {
        return _json({'error': 'try later'}, failCoversWith!);
      }
      final bytes = covers[cover[1]!];
      if (bytes == null) return _json({'error': 'not found'}, 404);
      final small = _smallCover(cover[1]!, r.url.queryParameters['w']);
      return http.Response.bytes(
        small ?? bytes,
        200,
        headers: {
          // as the server types them: an original by its extension, a small copy as it was made (a GIF's as a PNG)
          'content-type': small != null
              ? (cover[1]!.endsWith('.jpg') ? 'image/jpeg' : 'image/png')
              : switch (cover[1]!.substring(cover[1]!.lastIndexOf('.') + 1)) {
                  'jpg' => 'image/jpeg',
                  'gif' => 'image/gif',
                  'webp' => 'image/webp',
                  'svg' => 'image/svg+xml',
                  _ => 'image/png',
                },
          if (features.contains('cover-thumbnails')) ...{
            'cache-control': 'public, max-age=31536000, immutable',
            'etag':
                '"${cover[1]}-w${small == null ? 0 : _coverWidth(r.url.queryParameters['w'])}-1"',
          },
        },
      );
    }
    final upload = RegExp(r'^(/books|/movies)/(\d+)/cover$').firstMatch(path);
    if (r.method == 'POST' && upload != null) {
      if (failCoversWith != null) {
        return _json({'error': 'refused'}, failCoversWith!);
      }
      final rows = created[upload[1]!] ?? [];
      final i = rows.indexWhere((x) => x['id'] == int.parse(upload[2]!));
      if (i < 0) return _json({'error': 'not found'}, 404);
      final type = r.headers['content-type'] ?? '';
      if (!type.startsWith('multipart/form-data') ||
          !String.fromCharCodes(r.bodyBytes).contains('name="file"')) {
        return _json({'error': 'a picture is needed'}, 400);
      }
      coverUploads.add('${upload[1]}/${upload[2]}/cover');
      final name =
          '${(0x0abc000000000000 + coverUploads.length).toRadixString(16).padLeft(16, '0')}.png';
      covers[name] = r.bodyBytes;
      rows[i][upload[1] == '/books' ? 'cover_path' : 'poster_path'] = name;
      return _json({'cover_path': name});
    }
    final board = _boardRoute(r, path);
    if (board != null) return board;
    final tag = _tagRoute(r, path);
    if (tag != null) return tag;
    if (r.method == 'POST' && _createRoutes.contains(path)) {
      return _create(path, jsonDecode(r.body) as Map);
    }
    if (r.method == 'GET' && _listKeys.containsKey(path)) {
      return _read(
        path,
        r.url.queryParameters['id'],
        r.url.queryParameters['limit'],
        r.url.queryParameters['offset'],
      );
    }
    if (r.method == 'GET' && path == '/sync/changes') {
      if (!features.contains('incremental-sync')) {
        return _json({'error': 'no such route'}, 404);
      }
      return _feed(r);
    }
    final rate = RegExp(r'^/books/(\d+)/ratings$').firstMatch(path);
    if (rate != null && r.method == 'PUT') {
      if (!features.contains('ratings')) {
        return _json({'error': 'no such route'}, 404);
      }
      final hit = (created['/books'] ?? []).where(
        (x) => x['id'] == int.parse(rate[1]!),
      );
      if (hit.isEmpty) return _json({'error': 'not found'}, 404);
      final refusal = refuseRatings;
      if (refusal != null) return _json({'error': refusal}, 409);
      final row = hit.first;
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      ratingWrites.add({'id': row['id'], ...body});
      final ratings = Map<String, Object?>.from(
        (row['ratings'] as Map?) ?? const {},
      );
      for (final side in const ['book', 'audio']) {
        if (!body.containsKey(side)) continue;
        final was = Map<String, Object?>.from((ratings[side] as Map?) ?? {});
        was['own'] = body[side];
        ratings[side] = was;
      }
      row['ratings'] = ratings;
      return _json(row);
    }
    final shelf = RegExp(r'^(/books|/movies)/(\d+)/status$').firstMatch(path);
    if (shelf != null && r.method == 'PUT') {
      final rows = created[shelf[1]!] ?? [];
      final hit = rows.where((x) => x['id'] == int.parse(shelf[2]!));
      if (hit.isEmpty) return _json({'error': 'not found'}, 404);
      final row = hit.first;
      final body = jsonDecode(r.body) as Map;
      final to = body['status'] as String? ?? '';
      if (row['status'] == 'completed' &&
          to != '' &&
          to != 'reading' &&
          to != 'watching' &&
          to != 'completed') {
        return _json({
          'error':
              'a completed book can only be started again (reading) or cleared',
        }, 409);
      }
      statusWrites.add({'route': shelf[1], 'id': row['id'], ...body});
      final reads = [...((row['reads'] as List?) ?? const [])];
      if (to == 'completed') {
        reads.add({
          'started_at': '2026-11-01',
          'finished_at': '2026-11-07',
          'outcome': 'finished',
        });
      }
      row
        ..['status'] = to
        ..['progress'] = body['progress'] ?? 0
        ..['reads'] = reads;
      return _json(row);
    }
    final one = RegExp(
      r'^(/books|/movies|/annotations|/dialogues|/quotes)/(\d+)$',
    ).firstMatch(path);
    if (one != null) {
      final route = one[1]!;
      final id = int.parse(one[2]!);
      if (r.method == 'GET') {
        // The server has no GET /quotes/{id}; it answers 405, and the app asks `?id=` on the list.
        if (route == '/quotes') {
          return _json({'error': 'method not allowed'}, 405);
        }
        final rows = created[route] ?? [];
        final hit = rows.where((x) => x['id'] == id);
        return hit.isEmpty
            ? _json({'error': 'not found'}, 404)
            : _json(hit.first);
      }
      if (r.method == 'PUT') {
        return _update(route, id, jsonDecode(r.body) as Map);
      }
      if (r.method == 'DELETE') {
        if (failDeletesWith != null) {
          return _json({'error': 'refused'}, failDeletesWith!);
        }
        final rows = created[route] ?? [];
        if (!rows.any((x) => x['id'] == id)) {
          return _json({'error': 'not found'}, 404);
        }
        rows.removeWhere((x) => x['id'] == id);
        // a book or film takes its quotes with it, as the real server's bin does
        final childKey = route == '/books'
            ? ('/annotations', 'book_id')
            : route == '/movies'
            ? ('/dialogues', 'movie_id')
            : null;
        if (childKey != null) {
          created[childKey.$1]?.removeWhere((x) => x[childKey.$2] == id);
        }
        deleted.add('$route/$id');
        return _json({'ok': true});
      }
    }
    // the server's translation engine (Tippani ADR-0948): installed or not, and the admin's switch
    if (path == '/admin/translate') {
      if (r.method == 'PUT') {
        if (!translateInstalled) return _json({'error': 'none'}, 409);
        translateOn = (jsonDecode(r.body) as Map)['enabled'] == true;
        if (translateOn) {
          features.add('translate');
        } else {
          features.remove('translate');
        }
      }
      return _json({'installed': translateInstalled, 'enabled': translateOn});
    }
    if (r.method == 'GET' && path == '/auth/me') {
      return _json({
        'id': 1,
        'username': username,
        'is_admin': admin,
        'preferences': prefs,
        'avatar_path': avatar,
        'must_change_password': false,
      });
    }
    if (r.method == 'PUT' && path == '/auth/me') {
      final body = jsonDecode(r.body) as Map;
      username = '${body['username']}';
      return _json({'username': username});
    }
    if (r.method == 'PUT' && path == '/auth/me/preferences') {
      final body = Map<String, Object?>.from(jsonDecode(r.body) as Map);
      final daily = body['srDaily'];
      if (daily is int && daily != 0 && (daily < 5 || daily > 20)) {
        return _json({'error': 'srDaily must be between 5 and 20'}, 400);
      }
      final merged = {...prefs, ...body};
      if (merged['hideLibrary'] == true &&
          merged['hideCatalogue'] == true &&
          merged['hideQuotes'] == true) {
        return _json({
          'error': 'at least one of the Library, the Catalogue or Quotes has to stay visible — turn another one on first',
        }, 400);
      }
      prefWrites.add(body);
      prefs.addAll(body);
      return _json({'ok': true});
    }
    if (r.method == 'POST' && path == '/auth/me/preferences/reset') {
      final keys = (jsonDecode(r.body) as Map)['keys'];
      if (keys is! List || keys.isEmpty || keys.length > 100) {
        return _json({
          'error': 'keys must name between 1 and 100 preferences',
        }, 400);
      }
      prefResets++;
      prefs.removeWhere((k, _) => keys.contains(k));
      return _json({'ok': true});
    }
    if (r.method == 'POST' && path == '/auth/me/avatar') {
      avatar = '00000000000000a1.png';
      return _json({'avatar_path': avatar});
    }
    if (r.method == 'DELETE' && path == '/auth/me/avatar') {
      avatar = '';
      return _json({'avatar_path': ''});
    }
    if (r.method == 'POST' && path == '/auth/password') {
      final body = jsonDecode(r.body) as Map;
      // like the real route, a wrong current password is a 401
      if (body['current'] != password) {
        return _json({'error': 'current password is incorrect'}, 401);
      }
      if ('${body['new']}'.length < 8) {
        return _json({
          'error': 'new password must be at least 8 characters',
        }, 400);
      }
      password = '${body['new']}';
      return _json({'ok': true});
    }
    if (r.method == 'GET' && path == '/auth/notifications') {
      return _json({
        'settings': notify,
        'has_app_token': hasAppToken,
        'server_app_token': false,
      });
    }
    if (r.method == 'PUT' && path == '/auth/notifications') {
      final body = jsonDecode(r.body) as Map;
      for (final e in body.entries) {
        if (e.key == 'app_token') {
          hasAppToken = '${e.value}'.isNotEmpty;
        } else {
          notify['${e.key}'] = e.value;
        }
      }
      return _json({'ok': true});
    }
    if (r.method == 'POST' && path == '/auth/notifications/test') {
      notifyTests++;
      return _json({'ok': true});
    }
    if (path == '/auth/widget-key') {
      if (r.method == 'GET') {
        return _json(
          widgetKeyAt == null
              ? {'exists': false}
              : {'exists': true, 'created_at': widgetKeyAt},
        );
      }
      if (r.method == 'POST') {
        widgetKeyAt = '2026-11-07 12:00:00';
        return _json({'key': 'wk_live_abc123'});
      }
      if (r.method == 'DELETE') {
        widgetKeyAt = null;
        return _json({'ok': true});
      }
    }
    if (r.method == 'GET' && path == '/locales') {
      return _json({
        'builtin': ['en', 'bn'],
        'files': localeFiles,
      });
    }
    if (path == '/trash' && r.method == 'GET') {
      return _json({'trash': trash, 'days': 30});
    }
    final restore = RegExp(r'^/trash/(\d+)/restore$').firstMatch(path);
    if (restore != null && r.method == 'POST') {
      final id = int.parse(restore[1]!);
      final had = trash.any((e) => e['id'] == id);
      trash.removeWhere((e) => e['id'] == id);
      return had
          ? _json({'ok': true})
          : http.Response(jsonEncode({'error': 'not in the bin'}), 404);
    }
    final rule = RegExp(r'^/context-rules/(global|(book|movie)/(\d+))$')
        .firstMatch(path);
    if (rule != null) {
      final key = rule[1]!;
      if (r.method == 'GET') {
        return _json(contextRules[key] ?? {'before': null, 'after': null});
      }
      if (r.method == 'PUT') {
        final body = jsonDecode(r.body) as Map;
        contextRules[key] = {
          'before': body['before'] as int?,
          'after': body['after'] as int?,
        };
        contextWrites.add('$key ${r.body}');
        return _json(key == 'global' ? {} : {'changed': 2});
      }
    }
    if (r.method == 'GET' && path == '/auth/devices') {
      return _json({
        'devices': [
          for (final d in devices)
            {...d, if (revision >= 9 && d['id'] == currentId) 'current': true},
        ],
      });
    }
    if (r.method == 'POST' && path == '/auth/devices/revoke-all') {
      devices.clear();
      tokenValid = false;
      return http.Response('', 204);
    }
    final del = RegExp(r'^/auth/devices/(\d+)$').firstMatch(path);
    if (r.method == 'DELETE' && del != null) {
      final id = int.parse(del[1]!);
      final before = devices.length;
      devices.removeWhere((d) => d['id'] == id);
      return devices.length == before
          ? _json({'error': 'device not found'}, 404)
          : http.Response('', 204);
    }
    final ko = _koreader(r, path);
    if (ko != null) return ko;
    if (r.method == 'GET' && path == '/admin/logs') {
      if (!admin) return _json({'error': 'admin only'}, 403);
      final q = r.url.queryParameters;
      final levels = (q['level'] ?? '')
          .split(',')
          .where((l) => l.isNotEmpty)
          .toSet();
      final keyword = (q['q'] ?? '').toLowerCase();
      final before = int.tryParse(q['before'] ?? '');
      final limit = int.tryParse(q['limit'] ?? '') ?? 200;
      var rows = [
        for (final l in logLines)
          if ((levels.isEmpty || levels.contains(l['level'])) &&
              (keyword.isEmpty ||
                  (l['line'] as String).toLowerCase().contains(keyword)) &&
              (before == null || (l['id'] as int) < before))
            l,
      ];
      final more = rows.length > limit;
      if (more) rows = rows.sublist(0, limit);
      return _json({'lines': rows, 'more': more, 'from': 1000, 'upto': 99});
    }
    return _json({
      'error': 'no such route in the fake: ${r.method} $path',
    }, 404);
  }

  /// The KOReader routes, answered as the server does; null for any other path. Present only while the feature that
  /// names them is among [features], as on a server that has them.
  http.Response? _koreader(http.Request r, String path) {
    if (!path.startsWith('/koreader/')) return null;
    final shelfFeature = features.contains('koreader-shelf');
    final setupFeature = features.contains('koreader-setup');
    List<Map<String, Object?>> devs() => [
      for (final d in koreaderDevices)
        {
          'progress_at': '',
          'notes_at': '',
          ...d,
          'shelf_count': (koreaderShelves[d['id']] ?? const <int>[]).length,
        },
    ];
    if (path == '/koreader/setup') {
      if (!setupFeature) return _json({'error': 'no such route'}, 404);
      final base = {
        'server_address': 'https://q.example.org',
        'api_base': 'https://q.example.org/api',
        'devices': devs(),
        'steps': koreaderSteps,
      };
      if (r.method == 'GET') return _json(base);
      if (r.method == 'POST') {
        koreaderMinted++;
        return _json({
          ...base,
          'code': koreaderNextCode,
          'expires_at': '2026-12-12 10:15:00',
        }, 201);
      }
    }
    if (!shelfFeature) return _json({'error': 'no such route'}, 404);
    if (r.method == 'GET' && path == '/koreader/devices') {
      return _json({'devices': devs()});
    }
    final m = RegExp(r'^/koreader/devices/(\d+)/shelf(?:/(\d+))?$')
        .firstMatch(path);
    if (m == null) return null;
    final device = int.parse(m.group(1)!);
    if (!koreaderDevices.any((d) => d['id'] == device)) {
      return _json({'error': 'device not found'}, 404);
    }
    final shelf = koreaderShelves.putIfAbsent(device, () => []);
    if (m.group(2) == null && r.method == 'GET') {
      return _json({
        'device': {'id': device, 'name': 'device'},
        'books': [
          for (final id in shelf)
            {
              'book_id': id,
              'title': 'Book $id',
              'authors': '',
              'format': 'epub',
              'filename': '$id.epub',
              'size': 1,
              'md5': '',
              'added_at': '',
              'available': true,
            },
        ],
      });
    }
    final book = int.parse(m.group(2) ?? '0');
    if (r.method == 'PUT') {
      if (koreaderNoEbook.contains(book)) {
        return _json({
          'error': 'this work has no ebook in a library folder',
        }, 409);
      }
      if (!shelf.contains(book)) shelf.add(book);
      return _json({'device': device, 'book_id': book, 'on_shelf': true});
    }
    if (r.method == 'DELETE') {
      shelf.remove(book);
      return _json({'device': device, 'book_id': book, 'on_shelf': false});
    }
    return null;
  }

  /// Every answer the fake gave: the method, the path with its query, and how many bytes its body was. What a test
  /// reads to say how much a sync moved.
  final served = <({String method, String path, int bytes})>[];

  /// The bytes of every answer to a GET whose path (without the query) is [path].
  int bytesServed(String path) => [
    for (final s in served)
      if (s.method == 'GET' && s.path.split('?').first == path) s.bytes,
  ].fold(0, (a, b) => a + b);

  MockClient get client => MockClient((r) async {
    final answer = await handle(r);
    served.add((
      method: r.method,
      path: _route(r.url) + (r.url.hasQuery ? '?${r.url.query}' : ''),
      bytes: answer.bodyBytes.length,
    ));
    return answer;
  });

  ApiClient Function(Uri, String?) get factory =>
      (base, token) => ApiClient(base: base, token: token, client: client);

  List<String> get paths => [
    for (final r in requests) '${r.method} ${_route(r.url)}',
  ];
}
