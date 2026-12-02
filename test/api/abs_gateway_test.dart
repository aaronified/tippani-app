import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/abs_gateway.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';

/// THE SERVER'S AUDIOBOOKSHELF ROUTES, as the app calls them. It knows the addresses and JSON fields of Tippani ADR-0937
/// and ADR-0939, and answers through a mock HTTP client that records what was sent.
void main() {
  late List<String> seen;
  late Map<String, Object> answers;

  AbsGatewayApi api() {
    seen = [];
    final client = MockClient((req) async {
      seen.add('${req.method} ${req.url.path} ${req.body}');
      final a = answers['${req.method} ${req.url.path}'];
      return http.Response(
        jsonEncode(a ?? {}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    return AbsGatewayApi(
      ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 'device-token',
        client: client,
      ),
    );
  }

  test('a server that lists abs-gateway can be connected from the app, an older one cannot', () {
    Capabilities caps(Set<String> f) => Capabilities(
      version: '3.12.0',
      apiRevision: 15,
      minClientRevision: 1,
      features: f,
    );
    expect(serverHasAbsGateway(caps({'abs-gateway'})), isTrue);
    expect(serverHasAbsGateway(caps({'abs-integration'})), isFalse);
    expect(serverHasAbsGateway(null), isFalse);
  });

  test('connecting sends the address, username and password once and reads the status back', () async {
    answers = {
      'PUT /api/integrations/abs': {
        'connected': true,
        'address': 'https://abs.example.org',
        'username': 'aro',
        'libraries': <String>[],
      },
    };
    final c = await api().connect(
      address: 'https://abs.example.org',
      username: 'aro',
      password: 'pw',
    );
    expect(c.connected, isTrue);
    expect(c.username, 'aro');
    final sent = jsonDecode(seen.single.split(' ').skip(2).join(' ')) as Map;
    expect(sent, {
      'address': 'https://abs.example.org',
      'username': 'aro',
      'password': 'pw',
    });
  });

  test(
    'the status says when the saved sign-in is dead and when a sync is running',
    () async {
      answers = {
        'GET /api/integrations/abs': {
          'connected': true,
          'needs_login': true,
          'syncing': true,
          'linked': 212,
          'missing': 3,
          'libraries': ['lib-1'],
          'last_message': 'done',
        },
      };
      final c = await api().status();
      expect(c.needsLogin, isTrue);
      expect(c.syncing, isTrue);
      expect((c.linked, c.missing), (212, 3));
      expect(c.libraries, ['lib-1']);
    },
  );

  test('libraries show which are chosen, and choosing sends the ids', () async {
    answers = {
      'GET /api/integrations/abs/libraries': {
        'libraries': [
          {'id': 'lib-1', 'name': 'Audiobooks', 'chosen': true},
          {'id': 'lib-2', 'name': 'More', 'chosen': false},
        ],
      },
      'PUT /api/integrations/abs/libraries': {'connected': true},
    };
    final a = api();
    final libs = await a.libraries();
    expect(libs.map((l) => (l.id, l.chosen)), [
      ('lib-1', true),
      ('lib-2', false),
    ]);
    await a.chooseLibraries(['lib-2']);
    expect(seen.last, contains('"libraries":["lib-2"]'));
  });

  test('sync now returns the job id at once', () async {
    answers = {
      'POST /api/integrations/abs/sync': {'job_id': 7, 'running': false},
    };
    expect(await api().syncNow(), 7);
  });

  test('disconnect is a DELETE', () async {
    answers = {
      'DELETE /api/integrations/abs': {'connected': false},
    };
    await api().disconnect();
    expect(seen.single, startsWith('DELETE /api/integrations/abs'));
  });

  test('the token answer has the address, the token and when it runs out, and is refreshed a minute early', () async {
    final soon = DateTime.now().toUtc().add(const Duration(seconds: 30));
    answers = {
      'GET /api/integrations/abs/token': {
        'address': 'https://abs.example.org',
        'access_token': 'tok',
        'expires_at': soon.toIso8601String(),
      },
    };
    final t = await api().token();
    expect(t.accessToken, 'tok');
    expect(t.address, 'https://abs.example.org');
    expect(t.needsRefresh(DateTime.now()), isTrue);
    final later = AbsGatewayToken(
      address: 'a',
      accessToken: 't',
      expiresAt: DateTime.now().add(const Duration(minutes: 30)),
    );
    expect(later.needsRefresh(DateTime.now()), isFalse);
    expect(
      const AbsGatewayToken(
        address: 'a',
        accessToken: 't',
        expiresAt: null,
      ).needsRefresh(DateTime.now()),
      isFalse,
      reason: 'with no known expiry the token is kept until ABS refuses it',
    );
  });

  test('an answer without a token is an error, not an empty token', () async {
    answers = {
      'GET /api/integrations/abs/token': {'address': 'x'},
    };
    await expectLater(api().token(), throwsFormatException);
  });
}
