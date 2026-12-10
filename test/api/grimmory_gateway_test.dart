import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';

/// THE SERVER'S GRIMMORY ROUTES, as the app calls them. It knows the addresses and JSON fields of Tippani ADR-0954 to
/// ADR-0958, and answers through a mock HTTP client that records what was sent.
void main() {
  late List<String> seen;
  late Map<String, Object> answers;

  GrimmoryGatewayApi api() {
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
    return GrimmoryGatewayApi(
      ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 'device-token',
        client: client,
      ),
    );
  }

  test('a server that lists grimmory-sync can be connected from the app, an '
      'older one cannot', () {
    Capabilities caps(Set<String> f) => Capabilities(
      version: '3.16.0',
      apiRevision: 22,
      minClientRevision: 1,
      features: f,
    );
    expect(serverHasGrimmory(caps({'grimmory-sync'})), isTrue);
    expect(serverHasGrimmory(caps({'abs-gateway'})), isFalse);
    expect(serverHasGrimmory(null), isFalse);
  });

  test('the status reads the connection, the last sync and both ratings '
      'settings with the server\'s words', () async {
    answers = {
      'GET /api/integrations/grimmory': {
        'connected': true,
        'offline': false,
        'address': 'https://grimmory.example.org',
        'username': 'aro',
        'libraries': ['1', '2'],
        'last_run_at': '2026-12-09T10:00:00Z',
        'last_outcome': 'ok',
        'last_message': '412 books made',
        'linked': 412,
        'missing': 3,
        'syncing': true,
        'rating_scale': 10,
        'rating_words': 'Your own Grimmory rating is read as out of 10.',
        'push': true,
        'push_words': 'Your reading state and your book ratings are sent.',
      },
    };
    final s = await api().status();
    expect(s.connected, isTrue);
    expect(s.username, 'aro');
    expect(s.libraries, ['1', '2']);
    expect(s.linked, 412);
    expect(s.syncing, isTrue);
    expect(s.ratingScale, 10);
    expect(s.ratingWords, contains('out of 10'));
    expect(s.push, isTrue);
    expect(s.pushWords, contains('sent'));
  });

  test('a status with nothing in it reads as not connected, with the ratings '
      'not said and sending off', () async {
    answers = {
      'GET /api/integrations/grimmory': {'connected': false},
    };
    final s = await api().status();
    expect(s.connected, isFalse);
    expect(s.ratingScale, 0);
    expect(s.push, isFalse);
    expect(s.libraries, isEmpty);
  });

  test('connecting sends the address, username and password once', () async {
    answers = {
      'PUT /api/integrations/grimmory': {
        'connected': true,
        'address': 'https://grimmory.example.org',
        'username': 'aro',
      },
    };
    final c = api();
    final s = await c.connect(
      address: 'https://grimmory.example.org',
      username: 'aro',
      password: 'hunter2',
    );
    expect(s.connected, isTrue);
    expect(seen, hasLength(1));
    expect(jsonDecode(seen.single.split(' ').skip(2).join(' ')), {
      'address': 'https://grimmory.example.org',
      'username': 'aro',
      'password': 'hunter2',
    });
  });

  test('libraries, choosing them, syncing and disconnecting use the Grimmory '
      'routes', () async {
    answers = {
      'GET /api/integrations/grimmory/libraries': {
        'libraries': [
          {'id': '1', 'name': 'Books', 'chosen': true},
          {'id': '2', 'name': 'Comics', 'chosen': false},
        ],
      },
      'PUT /api/integrations/grimmory/libraries': {'connected': true},
      'POST /api/integrations/grimmory/sync': {'job_id': 9},
    };
    final c = api();
    final libs = await c.libraries();
    expect(libs.map((l) => '${l.id}:${l.name}:${l.chosen}'), [
      '1:Books:true',
      '2:Comics:false',
    ]);
    await c.chooseLibraries(['1', '2']);
    expect(await c.syncNow(), 9);
    await c.disconnect();
    expect(seen.map((s) => s.split(' ').take(2).join(' ')), [
      'GET /api/integrations/grimmory/libraries',
      'PUT /api/integrations/grimmory/libraries',
      'POST /api/integrations/grimmory/sync',
      'DELETE /api/integrations/grimmory',
    ]);
  });

  test(
    'settings are a PATCH that names only the sending switch, never a scale',
    () async {
      answers = {
        'PATCH /api/integrations/grimmory': {
          'connected': true,
          'rating_scale': 10,
          'push': true,
        },
      };
      final c = api();
      final a = await c.saveSettings(push: true);
      // a status that still carries the scale is read, and nothing ever sends one (Grimmory counts out of 10)
      expect(a.ratingScale, 10);
      expect(a.push, isTrue);
      expect(jsonDecode(seen[0].split(' ').skip(2).join(' ')), {'push': true});
    },
  );

  test(
    'the status carries the database setup and the words of a turn-off',
    () async {
      answers = {
        'GET /api/integrations/grimmory': {
          'connected': true,
          'db_state': 'ready',
          'db_words': 'Read as tippani_ro.',
          'db_host': 'db.example.org',
          'db_port': 3306,
          'db_name': 'grimmory',
          'db_user': 'tippani_ro',
          'words': 'It was removed.',
        },
      };
      final s = await api().status();
      expect(s.dbState, grimmoryDbReady);
      expect(s.dbWords, 'Read as tippani_ro.');
      expect(
        '${s.dbHost}:${s.dbPort}/${s.dbName}',
        'db.example.org:3306/grimmory',
      );
      expect(s.dbUser, 'tippani_ro');
      expect(s.words, 'It was removed.');
      // a server that says nothing about it reads as nothing
      expect(GrimmoryConnection.fromJson({'connected': true})!.dbState, '');
    },
  );

  test(
    'setting the database up is a PUT of the address and the login',
    () async {
      answers = {
        'PUT /api/integrations/grimmory/database': {
          'connected': true,
          'db_state': 'ready',
        },
      };
      final s = await api().setUpDatabase(
        host: 'db.example.org',
        port: grimmoryDatabasePort,
        name: grimmoryDatabaseName,
        adminUser: 'root',
        adminPassword: 'pw',
      );
      expect(s.dbState, grimmoryDbReady);
      expect(jsonDecode(seen.single.split(' ').skip(2).join(' ')), {
        'host': 'db.example.org',
        'port': 3306,
        'name': 'grimmory',
        'admin_user': 'root',
        'admin_password': 'pw',
      });
    },
  );

  test('turning it off sends the login only when one is given', () async {
    answers = {
      'DELETE /api/integrations/grimmory/database': {
        'connected': true,
        'db_state': 'not_set_up',
        'words': 'Removed.',
      },
    };
    final c = api();
    final a = await c.turnOffDatabase(adminUser: 'root', adminPassword: 'pw');
    expect(a!.words, 'Removed.');
    await c.turnOffDatabase();
    await c.turnOffDatabase(adminUser: '  ', adminPassword: 'x');
    expect(jsonDecode(seen[0].split(' ').skip(2).join(' ')), {
      'admin_user': 'root',
      'admin_password': 'pw',
    });
    expect(seen[1].split(' ').skip(2).join(' '), isEmpty);
    expect(seen[2].split(' ').skip(2).join(' '), isEmpty);
  });

  test('the database feature is its own', () {
    expect(
      serverHasGrimmoryDatabase(
        Capabilities(
          version: '3.16.1',
          apiRevision: 24,
          minClientRevision: 1,
          features: const {grimmoryFeature},
        ),
      ),
      isFalse,
    );
    expect(serverHasGrimmoryDatabase(null), isFalse);
  });
}
