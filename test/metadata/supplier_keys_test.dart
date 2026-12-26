// The supplier keys on the phone (ADR-0155): where they are kept, what goes to the server and what comes back, and that
// no value reaches a log, a backup or the plain preferences.
//
// Declared exception: there is no lookup on the phone to observe yet, so these ask [SupplierKeyValues], the interface the
// lookups will read, and know the server's two routes and the field names of its contract.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/harness/backup.dart';
import 'package:tippani/harness/files.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/settings/settings_backup.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

/// The server's side of the contract: what is saved, what it falls back on, and what it was written.
class Sources {
  Sources(FakeServer server, {this.hasValuesRoute = true, bool names = true}) {
    if (names) server.features.add('metadata-key-values');
    server.extra = (req, path) async {
      if (path == '/admin/metadata-keys/values') {
        if (!hasValuesRoute) return server.json({'error': 'not found'}, 404);
        reads++;
        return server.json({
          for (final f in SupplierField.texts) f: saved[f] ?? '',
          'google_scrape': saved['google_scrape'] == 'true',
          'default': defaults,
        });
      }
      if (path == '/admin/metadata-keys' && req.method == 'GET') {
        return server.json(<String, Object?>{});
      }
      if (path == '/admin/metadata-keys' && req.method == 'PUT') {
        if (refuse != null) return server.json({'error': refuse!}, 400);
        final body = jsonDecode(req.body) as Map<String, Object?>;
        writes.add(body);
        for (final e in body.entries) {
          saved[e.key] = e.value is bool
              ? (e.value == true ? 'true' : '')
              : '${e.value}';
        }
        return server.json({'ok': true});
      }
      return null;
    };
  }

  final bool hasValuesRoute;
  final saved = <String, String>{};
  final defaults = <String, String>{
    'tmdb_key': '',
    'tvdb_key': '',
    'igdb_client_id': '',
    'igdb_secret': '',
  };
  final writes = <Map<String, Object?>>[];
  var reads = 0;
  String? refuse;
}

/// A phone: its storage, the vault the keys are in, and the app's state over them.
class Phone {
  Phone(this.server, this.store, this.vault) {
    controller = AppController(store, clientFactory: server.factory);
  }

  final FakeServer server;
  final SettingsStore store;
  final MemoryKeyVault vault;
  late final AppController controller;
  final log = AppLog(writeDelay: null);
  final dropped = <RefusedWrite>[];
  late SupplierKeys keys;

  /// The app opening: the keys as `Harness.open` makes them, then the token is read.
  Future<void> open() async {
    keys = SupplierKeys(
      controller,
      vault,
      log: log,
      dropped: (d) async => dropped.addAll(d),
    );
    await controller.load();
    await keys.ready;
  }

  Future<void> pair() async {
    server.code = 'ABCD2345';
    await controller.pair('ABCD2345', 'My phone');
  }

  /// One run, and any the run asked for after itself.
  Future<void> sync() => keys.sync();
}

Future<Phone> phone(
  FakeServer server, {
  MemoryKeyVault? vault,
  bool withServer = true,
}) async {
  SharedPreferences.setMockInitialValues({
    if (withServer) 'server_url': 'https://q.example.org',
  });
  final p = Phone(
    server,
    SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    vault ?? MemoryKeyVault(),
  );
  await p.open();
  return p;
}

/// A phone paired as an admin, with the server's side.
Future<(Phone, Sources)> admin({bool hasValuesRoute = true}) async {
  final server = FakeServer(admin: true);
  final sources = Sources(server, hasValuesRoute: hasValuesRoute);
  final p = await phone(server);
  await p.pair();
  return (p, sources);
}

void main() {
  test('an admin\'s sync brings the server\'s keys and its defaults', () async {
    final (p, s) = await admin();
    s.saved.addAll({'tmdb_key': 'server-tmdb', 'google_scrape': 'true'});
    s.defaults['tvdb_key'] = 'built-in-tvdb';
    await p.sync();
    expect(p.keys.value('tmdb_key'), 'server-tmdb');
    expect(p.keys.value('tvdb_key'), 'built-in-tvdb');
    expect(p.keys.value('tvdb_pin'), '');
    expect(p.keys.googleScrape, isTrue);
    // nothing was written back, the default least of all
    expect(s.writes, isEmpty);

    // a change made on the web wins
    s.saved['tmdb_key'] = 'changed-on-the-web';
    await p.sync();
    expect(p.keys.value('tmdb_key'), 'changed-on-the-web');

    // and they are there when the app is opened again with no server
    p.server.unreachable = true;
    final again = Phone(p.server, p.store, p.vault);
    await again.open();
    expect(again.keys.value('tmdb_key'), 'changed-on-the-web');
    expect(again.keys.value('tvdb_key'), 'built-in-tvdb');
  });

  test('a change made on the phone sends only that field, later if the server '
      'cannot be reached', () async {
    final (p, s) = await admin();
    s.saved.addAll({'tmdb_key': 'old', 'amazon_cookie': 'kept'});
    await p.sync();

    p.server.unreachable = true;
    await p.keys.set('tmdb_key', ' new ');
    await p.sync();
    expect(p.keys.value('tmdb_key'), 'new');
    expect(p.keys.pending.value, 1);
    expect(s.writes, isEmpty);

    // it waits across a restart, and the server's older value does not come over it
    final again = Phone(p.server, p.store, p.vault);
    p.server.unreachable = false;
    await again.open();
    expect(again.keys.value('tmdb_key'), 'new');
    await again.sync();
    expect(s.writes, [
      {'tmdb_key': 'new'},
    ]);
    expect(again.keys.pending.value, 0);
    expect(s.saved['amazon_cookie'], 'kept');
  });

  test('clearing sends the empty value and leaves the default in effect; the '
      'switch goes as true or false', () async {
    final (p, s) = await admin();
    s.saved['tmdb_key'] = 'mine';
    s.defaults['tmdb_key'] = 'built-in';
    await p.sync();
    await p.keys.set('tmdb_key', '');
    await p.keys.set('google_scrape', 'true');
    await p.sync();
    expect(s.saved['tmdb_key'], '');
    expect(s.writes.expand((w) => w.keys), ['tmdb_key', 'google_scrape']);
    expect(s.writes.last, {'google_scrape': true});
    expect(p.keys.value('tmdb_key'), 'built-in');
    expect(p.keys.saved('tmdb_key'), '');
  });

  test('keys typed before pairing go up only into the fields the server has '
      'empty', () async {
    final server = FakeServer(admin: true);
    final s = Sources(server);
    s.saved['tmdb_key'] = 'servers-own';
    s.defaults['tvdb_key'] = 'built-in';
    final p = await phone(server);
    await p.keys.set('tmdb_key', 'typed-tmdb');
    await p.keys.set('google_books_key', 'typed-books');
    await p.keys.set('google_scrape', 'true');
    expect(server.requests, isEmpty);

    await p.pair();
    await p.sync();
    expect(s.writes, [
      {'google_books_key': 'typed-books'},
    ]);
    expect(p.keys.value('tmdb_key'), 'servers-own');
    expect(p.keys.value('google_books_key'), 'typed-books');
    // the switch is the server's to have off, and a default is never written back
    expect(p.keys.googleScrape, isFalse);
    expect(s.saved.containsKey('tvdb_key'), isFalse);

    // once offered they are not offered again: cleared on the web stays cleared
    s.saved['google_books_key'] = '';
    await p.sync();
    expect(s.writes, hasLength(1));
    expect(p.keys.value('google_books_key'), '');

    // signing out leaves what was typed before, and takes the server's
    await p.controller.unpair();
    expect(p.keys.value('tmdb_key'), 'typed-tmdb');
    expect(p.keys.value('google_books_key'), 'typed-books');
    expect(p.keys.value('tvdb_key'), '');
  });

  for (final (name, leave) in <(String, Future<void> Function(Phone))>[
    ('signing out', (p) => p.controller.unpair()),
    ('forgetting the server', (p) => p.controller.forget()),
    ('unpairing every device', (p) => p.controller.revokeAll()),
    (
      'the server unpairing the phone',
      (p) async {
        p.server.tokenValid = false;
        await p.controller.loadAccount();
      },
    ),
    (
      'another account',
      (p) async {
        p.server.username = 'bob';
        p.server.admin = false;
        await p.pair();
      },
    ),
  ]) {
    test(
      '$name removes the server\'s keys, its defaults and what waited',
      () async {
        final (p, s) = await admin();
        s.saved['tmdb_key'] = 'servers';
        s.defaults['tvdb_key'] = 'built-in';
        await p.sync();
        p.server.unreachable = true;
        await p.keys.set('amazon_cookie', 'waiting');
        await p.sync();
        p.server.unreachable = false;
        await leave(p);
        await p.sync();
        for (final f in ['tmdb_key', 'tvdb_key', 'amazon_cookie']) {
          expect(p.keys.value(f), '', reason: f);
        }
        expect(p.keys.pending.value, 0);
        for (final value in ['servers', 'built-in', 'waiting']) {
          expect(p.vault.text, isNot(contains(value)));
        }
        expect(s.saved.containsKey('amazon_cookie'), isFalse);
      },
    );
  }

  test('an admin made a reader keeps none of the server\'s keys', () async {
    final (p, s) = await admin();
    s.saved['tmdb_key'] = 'servers';
    await p.sync();
    p.server.admin = false;
    await p.controller.loadAccount();
    await p.sync();
    expect(p.keys.value('tmdb_key'), '');
    expect(p.vault.text, isNot(contains('servers')));
  });

  test(
    'a reader who is not an admin keeps keys on the phone, and the server is '
    'never asked',
    () async {
      final server = FakeServer(admin: false);
      Sources(server);
      final p = await phone(server);
      await p.pair();
      await p.keys.set('tmdb_key', 'my-own');
      await p.sync();
      expect(p.keys.value('tmdb_key'), 'my-own');
      expect(server.paths.where((x) => x.contains('metadata-keys')), isEmpty);
      await p.controller.unpair();
      expect(p.keys.value('tmdb_key'), 'my-own');
    },
  );

  test('with no server, keys are kept on the phone', () async {
    final p = await phone(FakeServer(), withServer: false);
    await p.keys.set('igdb_client_id', 'id-1');
    await p.keys.set('igdb_secret', 'secret-1');
    await p.keys.set('google_scrape', 'true');
    await p.sync();
    final again = Phone(p.server, p.store, p.vault);
    await again.open();
    expect(again.keys.value('igdb_client_id'), 'id-1');
    expect(again.keys.googleScrape, isTrue);
    expect(p.server.requests, isEmpty);
  });

  test(
    'a server without the values route is carried on with quietly',
    () async {
      final (p, s) = await admin(hasValuesRoute: false);
      await p.sync();
      await p.keys.set('tmdb_key', 'typed');
      await p.sync();
      expect(s.writes, [
        {'tmdb_key': 'typed'},
      ]);
      expect(p.keys.value('tmdb_key'), 'typed');
      expect(p.keys.pending.value, 0);
      expect(p.log.text(), isNot(contains('supplier')));
    },
  );

  test(
    'a server that does not name the feature is not asked for the values',
    () async {
      final server = FakeServer(admin: true);
      final s = Sources(server, names: false);
      final p = await phone(server);
      await p.pair();
      await p.keys.set('tmdb_key', 'typed');
      await p.sync();
      expect(s.reads, 0);
      expect(s.writes, [
        {'tmdb_key': 'typed'},
      ]);
      expect(p.keys.value('tmdb_key'), 'typed');
    },
  );

  test('a PIN is never used with the built-in TheTVDB key', () async {
    final (p, s) = await admin();
    s.saved['tvdb_pin'] = 'their-pin';
    s.defaults['tvdb_key'] = 'built-in';
    await p.sync();
    expect(p.keys.value('tvdb_key'), 'built-in');
    expect(p.keys.value('tvdb_pin'), '');
    s.saved['tvdb_key'] = 'their-own';
    await p.sync();
    expect(p.keys.value('tvdb_pin'), 'their-pin');
  });

  test('IGDB is in effect only with both its id and its secret', () async {
    final p = await phone(FakeServer(), withServer: false);
    await p.keys.set('igdb_client_id', 'id-1');
    expect(p.keys.value('igdb_client_id'), '');
    await p.keys.set('igdb_secret', 'secret-1');
    expect(p.keys.value('igdb_client_id'), 'id-1');
    expect(p.keys.value('igdb_secret'), 'secret-1');
    await p.keys.set('igdb_client_id', '');
    expect(p.keys.value('igdb_secret'), '');
  });

  test('half a credential typed before pairing is not put beside the server\'s '
      'other half', () async {
    final server = FakeServer(admin: true);
    final s = Sources(server);
    s.saved.addAll({'tvdb_key': 'their-key', 'igdb_client_id': 'their-id'});
    final p = await phone(server);
    await p.keys.set('tvdb_key', 'my-key');
    await p.keys.set('tvdb_pin', 'my-pin');
    await p.keys.set('igdb_client_id', 'my-id');
    await p.keys.set('igdb_secret', 'my-secret');
    await p.pair();
    await p.sync();
    expect(s.writes, isEmpty);
  });

  test('a whole credential typed before pairing goes up to a server that has '
      'neither half, or the same one', () async {
    final server = FakeServer(admin: true);
    final s = Sources(server);
    s.saved['igdb_client_id'] = 'my-id';
    final p = await phone(server);
    await p.keys.set('tvdb_key', 'my-key');
    await p.keys.set('tvdb_pin', 'my-pin');
    await p.keys.set('igdb_client_id', 'my-id');
    await p.keys.set('igdb_secret', 'my-secret');
    await p.pair();
    await p.sync();
    expect(s.saved, {
      'tvdb_key': 'my-key',
      'tvdb_pin': 'my-pin',
      'igdb_client_id': 'my-id',
      'igdb_secret': 'my-secret',
    });
  });

  test('a key the reader never saw is not cleared on a server that was never '
      'read', () async {
    final server = FakeServer(admin: true);
    final s = Sources(server, hasValuesRoute: false);
    s.saved['tmdb_key'] = 'on-the-server';
    final p = await phone(server);
    await p.keys.set('tmdb_key', 'typed-before');
    await p.pair();
    await p.sync();
    await p.keys.set('tmdb_key', '');
    await p.sync();
    expect(s.writes, isEmpty);
    expect(s.saved['tmdb_key'], 'on-the-server');
    expect(p.keys.value('tmdb_key'), '');
  });

  test(
    'a key saved from the server\'s own page is the phone\'s too, and nothing '
    'older is sent over it',
    () async {
      final (p, s) = await admin();
      await p.sync();
      p.server.unreachable = true;
      await p.keys.set('tmdb_key', 'older');
      await p.sync();
      p.server.unreachable = false;
      final page = PairedAdminService(
        p.controller,
        keySaved: p.keys.savedOnServer,
      );
      await page.saveMetadataKey('tmdb_key', 'newer');
      await p.sync();
      expect(s.saved['tmdb_key'], 'newer');
      expect(p.keys.value('tmdb_key'), 'newer');
      expect(s.writes.where((w) => w['tmdb_key'] == 'older'), isEmpty);
    },
  );

  test(
    'a change the server refuses is dropped and listed, without its words',
    () async {
      final (p, s) = await admin();
      s.saved['tmdb_key'] = 'stands';
      await p.sync();
      s.refuse = 'the key secret-value-123 is not valid';
      await p.keys.set('tmdb_key', 'secret-value-123');
      await p.sync();
      expect(p.keys.pending.value, 0);
      expect(p.keys.value('tmdb_key'), 'stands');
      expect(p.dropped.single.path, '/admin/metadata-keys');
      expect(p.dropped.single.reason, '');
      expect(p.log.text(), isNot(contains('secret-value-123')));
    },
  );

  test('no value reaches the log, a backup or the plain preferences', () async {
    const secrets = [
      'srv-tmdb-5f1c',
      'def-tvdb-9a2b',
      'typed-cookie-77aa',
      'typed-books-31cd',
    ];
    final server = FakeServer(admin: true);
    final s = Sources(server);
    s.saved['tmdb_key'] = secrets[0];
    s.defaults['tvdb_key'] = secrets[1];
    final p = await phone(server);
    await p.keys.set('amazon_cookie', secrets[2]);
    await p.pair();
    await p.sync();
    // a failing send, a server that answers with the value in its error, and a lost link
    server.refuseReadsWith = 500;
    await p.keys.set('google_books_key', secrets[3]);
    await p.sync();
    server.refuseReadsWith = null;
    s.refuse = 'bad value ${secrets[3]}';
    await p.keys.set('google_books_key', '${secrets[3]}x');
    await p.sync();
    server.unreachable = true;
    await p.sync();

    final backup = await BackupService(
      MemoryAppFiles(),
      contributors: [SettingsBackup(p.store)],
    ).collect();
    final preferences = await SharedPreferences.getInstance();
    final plain = [
      for (final k in preferences.getKeys()) '${preferences.get(k)}',
    ].join('\n');
    expect(p.log.text(includeHistory: true), isNotEmpty);
    for (final secret in secrets) {
      expect(p.log.text(includeHistory: true), isNot(contains(secret)));
      expect(backup.toText(), isNot(contains(secret)));
      expect(plain, isNot(contains(secret)));
    }
    // and the check can see one: it is in the vault
    expect(p.vault.text, contains(secrets[0]));
  });

  test(
    'the values are never kept in the phone\'s copy of the server',
    () async {
      final (p, s) = await admin();
      s.saved['tmdb_key'] = 'not-to-be-cached';
      await p.controller.withClient(
        (c) => c.getJson('/admin/metadata-keys/values'),
      );
      expect(p.controller.offline.read('/admin/metadata-keys/values'), isNull);
      final preferences = await SharedPreferences.getInstance();
      for (final k in preferences.getKeys()) {
        expect('${preferences.get(k)}', isNot(contains('not-to-be-cached')));
      }
    },
  );
}
