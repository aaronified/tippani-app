import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An Audiobookshelf server in memory, answering the way the owner's 2.37.2 does for the routes the app uses.
///
/// Refresh tokens rotate: a refresh token works once, then it is spent. A test that refreshes twice with
/// the same token gets 401, which is what a real server does and what a careless client would trip over.
class FakeAbs {
  FakeAbs() {
    client = MockClient.streaming((request, body) async {
      final text = await utf8.decodeStream(body);
      final r = await _handle(request, text);
      return http.StreamedResponse(
        Stream.value(utf8.encode(r.body)),
        r.statusCode,
        headers: r.headers,
      );
    });
  }

  late final http.Client client;

  /// Signs in as the Tippani server does with the reader's password, so [access] is a token the server can relay with.
  Future<void> signIn() async {
    final r = await client.post(
      Uri.parse('https://abs.example/login'),
      headers: {'content-type': 'application/json', 'x-return-tokens': 'true'},
      body: jsonEncode({'username': user, 'password': password}),
    );
    if (r.statusCode != 200) {
      throw StateError('fake ABS sign-in ${r.statusCode}');
    }
  }

  String version = '2.37.2';

  /// When false the server answers `/status` like some other program would.
  bool isAbs = true;
  List<String> authMethods = ['local', 'openid'];

  /// Whether `/api/me` says this user may download.
  bool canDownload = true;
  String user = 'test', password = '1234', userId = 'u-test';

  /// Failed logins allowed before the server answers 429.
  int loginLimit = 10;
  int failedLogins = 0;

  /// Every request as `METHOD path`, in order.
  final calls = <String>[];

  int _n = 0;
  String access = '', refresh = '';
  final spentRefresh = <String>{};

  /// When true the next authenticated request is refused once, as if the access token had just expired.
  bool expireAccess = false;

  /// The browser sign-in's redirect addresses the server accepts.
  List<String> allowedRedirects = [
    'audiobookshelf://oauth',
    'tippani://oauth/abs',
  ];

  /// Set when the listener took the book off Continue listening, or reset its progress.
  bool hiddenFromContinue = false, progressReset = false;

  /// The listener's progress on the one book: finished or not, how far in, and whether there is a record at all.
  /// A PATCH to it is kept in [patches].
  bool absFinished = false, absNoProgress = false;
  double absTime = 30.5;
  int absStartedAt = 0, absFinishedAt = 0;
  final patches = <Map<String, Object?>>[];

  final bookmarks = <int, Map<String, Object?>>{};

  /// Making or deleting a bookmark answers 500, as when the server fails half way through a move.
  bool failBookmarkCreate = false, failBookmarkDelete = false;

  /// The book's own page answers 404, as for a book taken off the server.
  bool bookGone = false;

  /// Every request fails to connect, as with no network.
  bool unreachable = false;
  final sessions = <String, Map<String, Object?>>{};

  /// More books in `lib-1` after [book]. With none, the list is the one book and says it has 143.
  final moreBooks = <Map<String, Object?>>[];

  /// The cover route answers 404, as for a book with no picture.
  bool coverMissing = false;

  /// A book for [moreBooks].
  static Map<String, Object?> makeBook(
    String id,
    String title,
    String author, {
    String year = '2020',
  }) => {
    'id': id,
    'libraryId': 'lib-1',
    'size': 1,
    'addedAt': 1,
    'updatedAt': 2,
    'media': {
      'duration': 3600,
      'numChapters': 0,
      'metadata': {
        'title': title,
        'authorName': author,
        'language': 'English',
        'publishedYear': year,
      },
    },
  };

  final book = <String, Object?>{
    'id': 'li-1',
    'libraryId': 'lib-1',
    'size': 9463408,
    'addedAt': 1,
    'updatedAt': 2,
    'media': {
      'duration': 1147.6,
      'numChapters': 2,
      'metadata': {
        'title': 'Sapiens',
        'authorName': 'Yuval Noah Harari',
        'narratorName': 'Derek Perkins',
        'asin': 'B00ICN066A',
        'isbn': null,
        'language': 'English',
        'publishedYear': '2015',
      },
      'chapters': [
        {'id': 0, 'title': 'One', 'start': 0, 'end': 600.5},
        {'id': 1, 'title': 'Two', 'start': 600.5, 'end': 1147.6},
      ],
      'tracks': [
        {
          'index': 1,
          'startOffset': 0,
          'duration': 1147.6,
          'mimeType': 'audio/mp4',
          'contentUrl': '/api/items/li-1/file/1',
        },
      ],
    },
  };

  String _mint() {
    _n++;
    access = 'access-$_n';
    refresh = 'refresh-$_n';
    return jsonEncode({
      'user': {
        'id': userId,
        'username': user,
        'type': 'user',
        'accessToken': access,
        'refreshToken': refresh,
        'bookmarks': <Object?>[],
      },
    });
  }

  static const _jsonType = {'content-type': 'application/json'};

  http.Response _json(Object? body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: _jsonType);

  http.Response _minted() => http.Response(_mint(), 200, headers: _jsonType);

  Future<http.Response> _handle(http.BaseRequest req, String body) async {
    final path = req.url.path;
    calls.add('${req.method} $path');
    if (unreachable) throw http.ClientException('no network');
    Map<String, Object?> json() =>
        body.isEmpty ? {} : Map<String, Object?>.from(jsonDecode(body) as Map);

    if (path == '/status') {
      return _json({
        'app': isAbs ? 'audiobookshelf' : 'jellyfin',
        'serverVersion': version,
        'isInit': true,
        'authMethods': authMethods,
        'authFormData': {
          'authOpenIDButtonText': 'Login with Authelia',
          'authOpenIDAutoLaunch': false,
        },
      });
    }
    if (path == '/login') {
      if (failedLogins >= loginLimit) return http.Response('Too many', 429);
      final j = json();
      if (j['username'] != user || j['password'] != password) {
        failedLogins++;
        return http.Response('Unauthorized', 401);
      }
      return _minted();
    }
    if (path == '/auth/openid') {
      final redirect = req.url.queryParameters['redirect_uri'] ?? '';
      if (!allowedRedirects.contains(redirect)) {
        return http.Response('Invalid redirect_uri', 400);
      }
      final state = req.url.queryParameters['state'];
      return http.Response(
        '',
        302,
        headers: {
          'location':
              'https://au.example/api/oidc/authorization?client_id=audiobookshelf&state=$state',
          'set-cookie':
              'auth_cb=abc123; Max-Age=300; Path=/; HttpOnly, other=1; Path=/',
        },
      );
    }
    if (path == '/auth/openid/callback') {
      final q = req.url.queryParameters;
      if (q['code'] != 'good-code' || (req.headers['Cookie'] ?? '').isEmpty) {
        return http.Response('Bad', 400);
      }
      return _minted();
    }
    if (path == '/auth/refresh') {
      final t = req.headers['x-refresh-token'] ?? '';
      if (t != refresh || spentRefresh.contains(t)) {
        return http.Response('Unauthorized', 401);
      }
      spentRefresh.add(t);
      return _minted();
    }

    // A cover needs no token, as on the real server; the books of [moreBooks] have one each too.
    final cover = RegExp(r'^/api/items/([^/]+)/cover$').firstMatch(path);
    if (cover != null &&
        cover[1] != 'li-1' &&
        moreBooks.any((b) => b['id'] == cover[1])) {
      if (coverMissing) return http.Response('', 404);
      return http.Response.bytes(
        const [0x52, 0x49, 0x46, 0x46],
        200,
        headers: const {'content-type': 'image/webp'},
      );
    }
    // A cover needs no token, as on the real server.
    if (path == '/api/items/li-1/cover') {
      if (coverMissing) return http.Response('', 404);
      return http.Response.bytes(
        const [0x52, 0x49, 0x46, 0x46],
        200,
        headers: const {'content-type': 'image/webp'},
      );
    }
    // Everything below needs the current access token.
    final bearer = (req.headers['Authorization'] ?? '').replaceFirst(
      'Bearer ',
      '',
    );
    if (expireAccess) {
      expireAccess = false;
      return http.Response('Unauthorized', 401);
    }
    if (bearer.isEmpty || bearer != access) {
      return http.Response('Unauthorized', 401);
    }

    if (path == '/api/libraries') {
      return _json({
        'libraries': [
          {'id': 'lib-1', 'name': 'My Books', 'mediaType': 'book'},
          {'id': 'lib-2', 'name': 'Podcasts', 'mediaType': 'podcast'},
        ],
      });
    }
    if (path == '/api/libraries/lib-1/items') {
      final page = int.parse(req.url.queryParameters['page'] ?? '0');
      final limit = int.parse(req.url.queryParameters['limit'] ?? '100');
      if (moreBooks.isEmpty) {
        return _json({
          'results': [book],
          'total': 143,
          'page': page,
        });
      }
      final all = [book, ...moreBooks];
      return _json({
        'results': all.skip(page * limit).take(limit).toList(),
        'total': all.length,
        'page': page,
      });
    }
    if (path == '/api/libraries/lib-1/personalized') {
      return _json([
        {
          'id': 'continue-listening',
          'type': 'book',
          'entities': hiddenFromContinue ? <Object?>[] : [book],
        },
      ]);
    }
    if (path == '/api/me/progress/pr-1/remove-from-continue-listening') {
      hiddenFromContinue = true;
      return http.Response('OK', 200);
    }
    if (path == '/api/me/progress/pr-1' && req.method == 'DELETE') {
      progressReset = true;
      hiddenFromContinue = true;
      absNoProgress = true;
      return http.Response('OK', 200);
    }
    if (path == '/api/me/progress/li-1' && req.method == 'PATCH') {
      final b = Map<String, Object?>.from(jsonDecode(body) as Map);
      patches.add(b);
      absNoProgress = false;
      if (b['isFinished'] is bool) absFinished = b['isFinished'] as bool;
      if (b['currentTime'] is num) {
        absTime = (b['currentTime'] as num).toDouble();
      }
      return http.Response('{}', 200);
    }
    if (path == '/api/me/listening-sessions') {
      return _json({
        'total': 1,
        'numPages': 1,
        'page': 0,
        'itemsPerPage': 20,
        'sessions': [
          {
            'id': 'ls-1',
            'libraryItemId': 'li-1',
            'displayTitle': 'Sapiens',
            'displayAuthor': 'Yuval Noah Harari',
            'timeListening': 1500,
            'startTime': 100,
            'currentTime': 1600,
            'startedAt': 1700000000000,
            'deviceInfo': {'clientName': 'Audiobookshelf'},
          },
        ],
      });
    }
    if (path == '/api/me/items-in-progress') {
      return _json({
        'libraryItems': [book],
      });
    }
    if (path == '/api/libraries/lib-1/series') {
      return _json({
        'results': [
          {
            'id': 'se-1',
            'name': 'Sapiens cycle',
            'books': [book],
          },
        ],
        'total': 1,
      });
    }
    if (path == '/api/libraries/lib-1/search') {
      final q = (req.url.queryParameters['q'] ?? '').toLowerCase();
      final hit = 'sapiens'.contains(q) && q.isNotEmpty;
      return _json({
        'book': hit
            ? [
                {'libraryItem': book},
              ]
            : <Object?>[],
        'series': hit
            ? [
                {
                  'series': {'id': 'se-1', 'name': 'Sapiens cycle'},
                  'books': [book],
                },
              ]
            : <Object?>[],
      });
    }
    // the books of [moreBooks]: their own pages and covers, for a fill over many
    final more = RegExp(r'^/api/items/([^/]+)$').firstMatch(path);
    if (more != null && more[1] != 'li-1') {
      final b = moreBooks.where((b) => b['id'] == more[1]).firstOrNull;
      if (b != null) {
        return _json({
          ...b,
          'media': {
            ...(b['media']! as Map),
            'metadata': {
              ...((b['media']! as Map)['metadata']! as Map),
              'description': 'About ${b['id']}.',
              'genres': ['Fiction'],
            },
          },
        });
      }
    }
    if (path == '/api/items/li-1') {
      if (bookGone) return http.Response('Not found', 404);
      return _json({
        ...book,
        'userMediaProgress': {
          'libraryItemId': 'li-1',
          'currentTime': absTime,
          'duration': 1147.6,
          'isFinished': false,
          'lastUpdate': 99,
        },
      });
    }
    if (path == '/api/me') {
      return _json({
        'id': userId,
        'username': user,
        'permissions': {'download': canDownload},
        'bookmarks': bookmarks.values.toList(),
        'mediaProgress': [
          if (!absNoProgress)
            {
              'id': 'pr-1',
              'libraryItemId': 'li-1',
              'currentTime': absFinished ? 1147.6 : absTime,
              'duration': 1147.6,
              'isFinished': absFinished,
              'lastUpdate': 99,
              'startedAt': absStartedAt,
              'finishedAt': absFinishedAt,
            },
        ],
      });
    }
    if (path == '/api/items/li-1/play') {
      final id = 'sess-${sessions.length + 1}';
      final media = book['media'] as Map<String, Object?>;
      sessions[id] = {'id': id, 'open': true};
      return _json({
        'id': id,
        'libraryItemId': 'li-1',
        'startTime': 30.5,
        'duration': 1147.6,
        'chapters': media['chapters'],
        'audioTracks': media['tracks'],
      });
    }
    final sync = RegExp(r'^/api/session/([^/]+)/(sync|close)$')
        .firstMatch(path);
    if (sync != null) {
      final s = sessions[sync.group(1)];
      if (s == null) return http.Response('Not found', 404);
      s['last'] = json();
      if (sync.group(2) == 'close') s['open'] = false;
      return http.Response('OK', 200);
    }
    if (path == '/api/session/local') {
      sessions['local-${sessions.length}'] = json();
      return http.Response('OK', 200);
    }
    if (path == '/api/me/item/li-1/bookmark' && req.method == 'POST') {
      if (failBookmarkCreate) return http.Response('boom', 500);
      final j = json();
      final time = (j['time'] as num).toInt();
      final b = {
        'libraryItemId': 'li-1',
        'time': time,
        'title': j['title'],
        'createdAt': 1000 + bookmarks.length,
      };
      bookmarks[time] = b;
      return _json(b);
    }
    final del = RegExp(r'^/api/me/item/li-1/bookmark/(\d+)$').firstMatch(path);
    if (del != null && req.method == 'DELETE') {
      if (failBookmarkDelete) return http.Response('boom', 500);
      bookmarks.remove(int.parse(del.group(1)!));
      return http.Response('OK', 200);
    }
    return http.Response('Not found', 404);
  }
}
