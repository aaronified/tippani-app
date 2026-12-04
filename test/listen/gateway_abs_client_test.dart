import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/abs/abs_models.dart';
import 'package:tippani/listen/abs/gateway_abs_client.dart';

import '../support/fake_abs.dart';

const _absAddress = 'https://abs.example';
const _gw = '/api/integrations/abs';

Capabilities _caps(Set<String> f) => Capabilities(
  version: '3.12.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: f,
);

/// THE TIPPANI SERVER'S AUDIOBOOKSHELF GATEWAY, in memory: it answers the status and the token, and relays every allowed
/// call to a [FakeAbs] as the signed-in reader, answering as Audiobookshelf did. It records what the phone sent.
class FakeTippani {
  FakeTippani(this.abs) {
    client = MockClient((req) async {
      seen.add(
        _Seen(
          req.method,
          req.url.path,
          req.url.query,
          req.body,
          req.headers['Authorization'] ?? '',
        ),
      );
      if (down) throw http.ClientException('no route to host');
      final path = req.url.path;
      if (path == '$_gw/token') {
        tokenCalls++;
        if (failWith != null) return _error(failWith!.$1, failWith!.$2);
        return _json({
          'address': _absAddress,
          'access_token': tokens.removeAt(0),
          if (expiresAt != null)
            'expires_at': expiresAt!.toUtc().toIso8601String(),
        });
      }
      if (path == _gw) {
        statusCalls++;
        return _json(status);
      }
      if (path.startsWith('$_gw/api/')) {
        if (failWith != null) return _error(failWith!.$1, failWith!.$2);
        final rest = path.substring('$_gw/'.length);
        final relay = http.Request(
          req.method,
          Uri.parse('$_absAddress/$rest').replace(query: req.url.query),
        )..headers['Authorization'] = 'Bearer ${abs.access}';
        if (req.body.isNotEmpty) {
          relay.headers['Content-Type'] = 'application/json';
          relay.body = req.body;
        }
        final r = await http.Response.fromStream(await abs.client.send(relay));
        if (r.statusCode == 401 || r.statusCode >= 500) {
          return _error(502, 'Audiobookshelf did not answer.');
        }
        if (r.statusCode >= 400) {
          return _error(r.statusCode, 'Audiobookshelf said no.');
        }
        return http.Response(
          r.body,
          r.statusCode,
          headers: {'content-type': r.headers['content-type'] ?? 'text/plain'},
        );
      }
      return _error(404, 'no such route');
    });
  }

  final FakeAbs abs;
  late final http.Client client;
  final seen = <_Seen>[];
  int statusCalls = 0, tokenCalls = 0;
  bool down = false;

  /// Every call answers this status and words, as the server does when Audiobookshelf needs the password (409) or
  /// does not answer (502).
  (int, String)? failWith;
  DateTime? expiresAt;
  final tokens = <String>[];
  Map<String, Object?> status = connectedStatus();

  static Map<String, Object?> connectedStatus({
    bool connected = true,
    bool needsLogin = false,
    bool offline = false,
  }) => {
    'connected': connected,
    'needs_login': needsLogin,
    'offline': offline,
    'address': _absAddress,
    'username': 'test',
    'libraries': ['lib-1'],
  };

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(int status, String words) => http.Response(
    jsonEncode({'error': words}),
    status,
    headers: {'content-type': 'application/json'},
  );

  /// Calls to the gateway's relay, as `METHOD path?query` after `/api/integrations/abs/`.
  List<String> get relayed => [
    for (final s in seen)
      if (s.path.startsWith('$_gw/api/'))
        '${s.method} ${s.path.substring('$_gw/'.length)}${s.query.isEmpty ? '' : '?${s.query}'}',
  ];
}

class _Seen {
  _Seen(this.method, this.path, this.query, this.body, this.auth);
  final String method, path, query, body, auth;
}

void main() {
  late FakeAbs abs;
  late FakeTippani server;
  late DateTime now;
  late Set<String> features;

  AbsGateway makeGateway({http.Client? absHttp}) => AbsGateway(
    run: <T>(Future<T> Function(ApiClient c) run) => run(
      ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 'device-token',
        client: server.client,
      ),
    ),
    capabilities: () => _caps(features),
    httpClient: absHttp ?? abs.client,
    now: () => now,
  );

  setUp(() async {
    abs = FakeAbs();
    // the server's own sign-in to ABS; the phone never sees these tokens
    await AbsClient(
      _absAddress,
      client: abs.client,
    ).loginWithPassword('test', '1234');
    server = FakeTippani(abs);
    now = DateTime.utc(2026, 12, 4, 12);
    features = {'abs-gateway'};
  });

  Future<GatewayAbsClient> make() async {
    final g = makeGateway();
    await g.refresh();
    final c = g.client();
    expect(c, isNotNull);
    return c!;
  }

  group('control calls go to the server', () {
    test(
      'each call has its own gateway path, method, query and body',
      () async {
        final c = await make();
        await c.libraries();
        await c.books('lib-1', page: 2, limit: 50);
        await c.book('li-1');
        await c.inProgress();
        await c.series('lib-1');
        await c.search('lib-1', 'sap');
        await c.me();
        await c.listeningSessions(page: 1, perPage: 5);
        await c.setProgress(
          'li-1',
          finished: true,
          currentTime: 10,
          duration: 100,
        );
        await c.removeFromContinueListening('pr-1');
        await c.openPlaySession('li-1', deviceId: 'dev-1');
        await c.syncSession(
          'sess-1',
          currentTime: 5,
          listened: 4,
          duration: 100,
        );
        await c.closeSession('sess-1', currentTime: 6, listened: 1);
        await c.uploadLocalSession({'id': 'local-1'});
        await c.createBookmark('li-1', time: 30, title: 'here');
        await c.deleteBookmark('li-1', 30);
        await c.resetProgress('pr-1');

        expect(server.relayed, [
          'GET api/libraries',
          'GET api/libraries/lib-1/items?limit=50&page=2&sort=media.metadata.title&minified=1',
          'GET api/items/li-1?expanded=1&include=progress',
          'GET api/libraries',
          'GET api/libraries/lib-1/personalized',
          'GET api/libraries/lib-1/series?limit=100&page=0&sort=name',
          'GET api/libraries/lib-1/search?q=sap&limit=25',
          'GET api/me',
          'GET api/me/listening-sessions?itemsPerPage=5&page=1',
          'PATCH api/me/progress/li-1',
          'GET api/me/progress/pr-1/remove-from-continue-listening',
          'POST api/items/li-1/play',
          'POST api/session/sess-1/sync',
          'POST api/session/sess-1/close',
          'POST api/session/local',
          'POST api/me/item/li-1/bookmark',
          'DELETE api/me/item/li-1/bookmark/30',
          'DELETE api/me/progress/pr-1',
        ]);
        final bodies = {
          for (final s in server.seen)
            if (s.body.isNotEmpty) '${s.method} ${s.path}': jsonDecode(s.body),
        };
        expect(bodies['PATCH $_gw/api/me/progress/li-1'], {
          'isFinished': true,
          'currentTime': 10,
          'duration': 100,
          'progress': 0.1,
        });
        expect(bodies['POST $_gw/api/me/item/li-1/bookmark'], {
          'time': 30,
          'title': 'here',
        });
        expect(
          (bodies['POST $_gw/api/session/sess-1/sync'] as Map)['timeListened'],
          4,
        );
        // nothing went to Audiobookshelf itself, and the server was asked as this phone
        expect(abs.calls.where((c) => c.contains('/login')), hasLength(1));
        expect(
          server.seen
              .where((s) => s.path.startsWith('$_gw/api/'))
              .map((s) => s.auth)
              .toSet(),
          {'Bearer device-token'},
        );
      },
    );

    test(
      'Audiobookshelf JSON parses into the models the screens use',
      () async {
        final c = await make();
        final page = await c.books('lib-1');
        expect(page.total, 143);
        expect(page.books.single.id, 'li-1');
        expect((await c.libraries()).map((l) => l.id), ['lib-1', 'lib-2']);
        expect((await c.book('li-1')).progress?.currentTime, 30.5);
        expect((await c.inProgress()).single.id, 'li-1');
        expect((await c.series('lib-1')).single.name, 'Sapiens cycle');
        expect((await c.search('lib-1', 'sap')).books.single.id, 'li-1');
        expect((await c.listeningSessions()).total, 1);
        final me = await c.me();
        expect(me.username, 'test');
        expect(me.progress.single.currentTime, 30.5);
        final s = await c.openPlaySession('li-1', deviceId: 'dev-1');
        expect(s.id, 'sess-1');
        expect(s.tracks, isNotEmpty);
        final b = await c.createBookmark('li-1', time: 30, title: 'here');
        expect(b.title, 'here');
        expect((await c.me()).bookmarks.single.time, 30);
        // a bare OK from Audiobookshelf is a success, not a bad answer
        await c.syncSession('sess-1', currentTime: 1, listened: 1, duration: 9);
        await c.deleteBookmark('li-1', 30);
        expect((await c.me()).bookmarks, isEmpty);
      },
    );
  });

  group('failures become the exceptions the screens handle', () {
    Future<AbsException> failureOf(Future<Object?> call) async {
      try {
        await call;
      } on AbsException catch (e) {
        return e;
      }
      fail('did not throw');
    }

    test('409, not connected or needs signing in, is unauthorised with the server words', () async {
      final c = await make();
      server.failWith = (409, 'Audiobookshelf needs you to sign in again.');
      final e = await failureOf(c.libraries());
      expect(e.failure, AbsFailure.unauthorised);
      expect(e.detail, 'Audiobookshelf needs you to sign in again.');
    });

    test(
      '502, Audiobookshelf not answering, is a server failure with the words',
      () async {
        final c = await make();
        server.failWith = (502, 'Audiobookshelf did not answer.');
        final e = await failureOf(c.me());
        expect(e.failure, AbsFailure.server);
        expect(e.detail, 'Audiobookshelf did not answer.');
      },
    );

    test('other answers and no answer map to the same words the direct client uses', () async {
      final c = await make();
      server.failWith = (404, 'not found');
      expect((await failureOf(c.book('x'))).failure, AbsFailure.notFound);
      server.failWith = (403, 'no');
      expect((await failureOf(c.me())).failure, AbsFailure.forbidden);
      server.failWith = (429, 'slow down');
      expect((await failureOf(c.me())).failure, AbsFailure.rateLimited);
      server.failWith = (401, 'bad device token');
      expect((await failureOf(c.me())).failure, AbsFailure.unauthorised);
      server.failWith = null;
      server.down = true;
      expect((await failureOf(c.me())).failure, AbsFailure.network);
    });

    test('a 409 makes the next call use the direct path without waiting for the cache', () async {
      final g = makeGateway();
      await g.refresh();
      final c = g.client()!;
      server.status = FakeTippani.connectedStatus(needsLogin: true);
      server.failWith = (409, 'sign in again');
      await failureOf(c.me());
      await g.refresh(); // joins the re-read the 409 started
      expect(g.client(), isNull);
    });
  });

  group('bytes go to Audiobookshelf with the short-lived token', () {
    test(
      'cover and stream addresses use the address the server gave',
      () async {
        final c = await make();
        expect(
          c.coverUri('li-1', width: 160, stamp: 7).toString(),
          '$_absAddress/api/items/li-1/cover?width=160&format=webp&ts=7',
        );
        expect(
          c.streamUri('/api/items/li-1/file/1').toString(),
          '$_absAddress/api/items/li-1/file/1',
        );
      },
    );

    test(
      'headers carry a token fetched from the server, never the refresh token',
      () async {
        server.tokens.add('byte-token-1');
        final c = await make();
        expect(await c.authHeaders(), {'Authorization': 'Bearer byte-token-1'});
        expect(c.streamHeaders(), {'Authorization': 'Bearer byte-token-1'});
        expect(server.tokenCalls, 1);
      },
    );

    test('streamHeaders before any token was fetched says sign in', () async {
      final c = await make();
      expect(
        c.streamHeaders,
        throwsA(
          isA<AbsException>().having(
            (e) => e.failure,
            'failure',
            AbsFailure.unauthorised,
          ),
        ),
      );
    });

    test(
      'a kept token is reused, and one with under a minute left is replaced',
      () async {
        server
          ..tokens.addAll(['t1', 't2'])
          ..expiresAt = now.add(const Duration(minutes: 10));
        final c = await make();
        expect((await c.authHeaders())['Authorization'], 'Bearer t1');
        expect((await c.authHeaders())['Authorization'], 'Bearer t1');
        expect(server.tokenCalls, 1);
        now = now.add(const Duration(minutes: 9, seconds: 30));
        expect((await c.authHeaders())['Authorization'], 'Bearer t2');
        expect(server.tokenCalls, 2);
      },
    );

    test(
      'a 401 from Audiobookshelf gets one new token and one more try',
      () async {
        server.tokens.addAll(['stale', 'fresh', 'unused']);
        final seenAuth = <String>[];
        final absHttp = MockClient((req) async {
          seenAuth.add(req.headers['Authorization'] ?? '');
          return req.headers['Authorization'] == 'Bearer fresh'
              ? http.Response.bytes(const [1, 2, 3], 200)
              : http.Response('', 401);
        });
        final g = makeGateway(absHttp: absHttp);
        await g.refresh();
        final bytes = await g.client()!.coverBytes('li-1');
        expect(bytes, [1, 2, 3]);
        expect(seenAuth, ['Bearer stale', 'Bearer fresh']);
        expect(server.tokenCalls, 2);
      },
    );

    test(
      'a token Audiobookshelf keeps refusing is tried twice, not forever',
      () async {
        server.tokens.addAll(['a', 'b', 'c']);
        var asks = 0;
        final absHttp = MockClient((req) async {
          asks++;
          return http.Response('', 401);
        });
        final g = makeGateway(absHttp: absHttp);
        await g.refresh();
        expect(await g.client()!.coverBytes('li-1'), isNull);
        expect(asks, 2);
        expect(server.tokenCalls, 2);
      },
    );

    test('a 409 for the token is unauthorised', () async {
      final c = await make();
      server.failWith = (409, 'sign in again');
      await expectLater(
        c.authHeaders(),
        throwsA(
          isA<AbsException>()
              .having((e) => e.failure, 'failure', AbsFailure.unauthorised)
              .having((e) => e.detail, 'detail', 'sign in again'),
        ),
      );
    });
  });

  group('which client the account hands out', () {
    late MemoryAbsTokenStore tokens;
    late AbsGateway gateway;

    AbsAccount account() => AbsAccount(
      tokens: tokens,
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: abs.client,
      gateway: gateway,
    );

    Future<AbsAccount> signedInPhone() async {
      await tokens.write(
        'phone',
        const AbsConnection(
          serverUrl: _absAddress,
          tokens: AbsTokens(
            access: 'phone-access-token',
            refresh: 'phone-refresh-token',
            userId: 'u',
            username: 'test',
          ),
        ),
      );
      final a = account();
      await a.load();
      await gateway.refresh();
      return a;
    }

    setUp(() {
      tokens = MemoryAbsTokenStore();
      gateway = makeGateway();
    });

    test(
      'a connected server with the feature gets the gateway client',
      () async {
        final a = await signedInPhone();
        expect(a.client(), isA<GatewayAbsClient>());
        expect(a.viaGateway, isTrue);
      },
    );

    test('an old server, with no abs-gateway, gets the direct client and no status request', () async {
      features = {};
      final a = await signedInPhone();
      expect(a.client(), isNot(isA<GatewayAbsClient>()));
      expect(a.client(), isA<AbsClient>());
      expect(server.statusCalls, 0);
    });

    test('a server that is not connected gets the direct client', () async {
      server.status = FakeTippani.connectedStatus(connected: false);
      final a = await signedInPhone();
      expect(a.client(), isNot(isA<GatewayAbsClient>()));
      expect(a.client(), isNotNull);
    });

    test(
      'a connection that needs the password again gets the direct client',
      () async {
        server.status = FakeTippani.connectedStatus(needsLogin: true);
        final a = await signedInPhone();
        expect(a.client(), isNot(isA<GatewayAbsClient>()));
      },
    );

    test('a server in offline mode, or one that cannot be asked, gets the direct client', () async {
      server.status = FakeTippani.connectedStatus(offline: true);
      expect((await signedInPhone()).client(), isNot(isA<GatewayAbsClient>()));
      server.status = FakeTippani.connectedStatus();
      server.down = true;
      await gateway.refresh(force: true);
      expect(gateway.client(), isNull);
    });

    test(
      'with no sign-in on the phone and no gateway there is no client',
      () async {
        features = {};
        final a = account();
        await a.load();
        await gateway.refresh();
        expect(a.client(), isNull);
      },
    );

    test(
      'the choice switches after the settings screen connects or disconnects',
      () async {
        server.status = FakeTippani.connectedStatus(connected: false);
        final a = await signedInPhone();
        var told = 0;
        a.addListener(() => told++);
        expect(a.client(), isNot(isA<GatewayAbsClient>()));
        // the screen connects the server, then says so
        server.status = FakeTippani.connectedStatus();
        await a.gatewayChanged();
        expect(a.client(), isA<GatewayAbsClient>());
        // and disconnects it
        server.status = FakeTippani.connectedStatus(connected: false);
        await a.gatewayChanged();
        expect(a.client(), isNot(isA<GatewayAbsClient>()));
        expect(told, greaterThanOrEqualTo(2));
      },
    );

    test(
      'the status is kept for a minute, not asked for on every call',
      () async {
        final a = await signedInPhone();
        final asked = server.statusCalls;
        for (var i = 0; i < 5; i++) {
          a.client();
        }
        expect(server.statusCalls, asked);
        now = now.add(const Duration(seconds: 61));
        a.client();
        a.client();
        await gateway.refresh();
        expect(server.statusCalls, asked + 1);
      },
    );

    test(
      'the phone\'s own Audiobookshelf tokens never reach the Tippani server',
      () async {
        server.tokens.add('byte-token');
        final a = await signedInPhone();
        final c = a.client()!;
        await c.me();
        await c.createBookmark('li-1', time: 1, title: 'x');
        await (c as GatewayAbsClient).authHeaders();
        await c.coverBytes('li-1');
        expect(server.seen, isNotEmpty);
        for (final s in server.seen) {
          for (final text in [s.auth, s.body, s.query, s.path]) {
            expect(text, isNot(contains('phone-access-token')));
            expect(text, isNot(contains('phone-refresh-token')));
          }
        }
      },
    );
  });
}
