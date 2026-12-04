import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/settings/server_mirror.dart';
import 'package:tippani/settings/settings_backup.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

/// The native copy, as the player sees it: what it holds now and every call made to it.
class HeldMirror implements ServerMirror {
  ({String address, String token})? held;
  final calls = <String>[];
  Object? failWith;

  @override
  Future<void> set(String address, String token) async {
    calls.add('set');
    if (failWith != null) throw failWith!;
    held = (address: address, token: token);
  }

  @override
  Future<void> clear() async {
    calls.add('clear');
    if (failWith != null) throw failWith!;
    held = null;
  }
}

/// A vault that records whether the native copy was already gone when the token was cleared.
class CheckingVault extends MemoryTokenVault {
  CheckingVault(this.mirror);
  final HeldMirror mirror;
  bool? mirrorGoneAtClear;

  @override
  Future<void> clear() async {
    mirrorGoneAtClear = mirror.held == null;
    await super.clear();
  }
}

Future<(SettingsStore, MemoryTokenVault, HeldMirror)> store([
  Map<String, Object> saved = const {},
]) async {
  SharedPreferences.setMockInitialValues(saved);
  final mirror = HeldMirror();
  final vault = MemoryTokenVault();
  final s = SettingsStore(
    await SharedPreferences.getInstance(),
    vault,
    mirror: mirror,
  );
  return (s, vault, mirror);
}

const _server = {'server_url': 'https://q.example.org'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("the player's copy of the server address and token", () {
    test('pairing gives the player the address and the token', () async {
      final (s, _, m) = await store();
      await s.setServerUrl('https://q.example.org');
      expect(m.held, isNull, reason: 'no token yet, so nothing to hand over');
      await s.setToken('tok-1');
      expect(m.held, (address: 'https://q.example.org', token: 'tok-1'));
    });

    test('a new token replaces the old one in the player', () async {
      final (s, _, m) = await store(_server);
      await s.setToken('old');
      await s.setToken('new');
      expect(m.held!.token, 'new');
    });

    test('the address is handed over without a trailing slash', () async {
      final (s, _, m) = await store({'server_url': 'https://q.example.org/'});
      await s.setToken('t');
      expect(m.held!.address, 'https://q.example.org');
    });

    test('at start the player is given what the phone holds', () async {
      final (s, vault, m) = await store(_server);
      await vault.write('tok-9');
      await s.syncServerMirror();
      expect(m.held, (address: 'https://q.example.org', token: 'tok-9'));
    });

    test('at start a copy the phone no longer backs is cleared', () async {
      final (s, _, m) = await store(_server);
      m.held = (address: 'https://q.example.org', token: 'left-over');
      await s.syncServerMirror();
      expect(m.held, isNull, reason: 'no token here, so none there');

      final (s2, vault2, m2) = await store();
      await vault2.write('t');
      m2.held = (address: 'https://x', token: 't');
      await s2.syncServerMirror();
      expect(m2.held, isNull, reason: 'a token with no server is no pairing');
    });

    test(
      "pointing the app at another server drops the player's copy",
      () async {
        final (s, vault, m) = await store({
          'server_url': 'https://old.example.org',
        });
        await vault.write('tok');
        await s.syncServerMirror();
        expect(m.held, isNotNull);
        await s.setServerUrl('https://new.example.org');
        expect(m.held, isNull);
      },
    );

    test(
      "forgetToken clears the player's copy, before the token is removed",
      () async {
        SharedPreferences.setMockInitialValues(_server);
        final m = HeldMirror();
        final vault = CheckingVault(m);
        final s = SettingsStore(
          await SharedPreferences.getInstance(),
          vault,
          mirror: m,
        );
        await s.setToken('tok');
        expect(m.held, isNotNull);
        await s.forgetToken();
        expect(m.held, isNull);
        expect(vault.mirrorGoneAtClear, isTrue);
        expect(await vault.read(), isNull);
      },
    );

    test(
      "forgetServer clears the player's copy, before the token is removed",
      () async {
        SharedPreferences.setMockInitialValues(_server);
        final m = HeldMirror();
        final vault = CheckingVault(m);
        final s = SettingsStore(
          await SharedPreferences.getInstance(),
          vault,
          mirror: m,
        );
        await s.setToken('tok');
        await s.forgetServer();
        expect(m.held, isNull);
        expect(vault.mirrorGoneAtClear, isTrue);
      },
    );

    test(
      'a native side that fails does not stop the phone forgetting its token',
      () async {
        final (s, vault, m) = await store(_server);
        await s.setToken('tok');
        m.failWith = PlatformException(code: 'server_failed');
        await s.forgetToken();
        expect(await vault.read(), isNull);
        m.failWith = MissingPluginException();
        await s.setToken('again');
        await s.forgetServer();
        expect(s.serverUrl, isNull);
      },
    );
  });

  group("every path that clears the token clears the player's copy", () {
    Future<(AppController, SettingsStore, HeldMirror, FakeServer)>
    paired() async {
      SharedPreferences.setMockInitialValues(_server);
      final m = HeldMirror();
      final server = FakeServer();
      final settings = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
        mirror: m,
      );
      final c = AppController(
        settings,
        clientFactory: server.factory,
        log: AppLog(),
      );
      await c.pair('ABCD2345', 'My phone');
      expect(c.paired, isTrue);
      expect(m.held, (address: 'https://q.example.org', token: 'tok-1234'));
      return (c, settings, m, server);
    }

    test('unpair', () async {
      final (c, _, m, _) = await paired();
      await c.unpair();
      expect(m.held, isNull);
    });

    test('unpair every device', () async {
      final (c, _, m, _) = await paired();
      await c.revokeAll();
      expect(m.held, isNull);
    });

    test('forgetting the server', () async {
      final (c, _, m, _) = await paired();
      await c.forget();
      expect(m.held, isNull);
    });

    test('a token the server refuses', () async {
      final (c, _, m, server) = await paired();
      server.tokenValid = false;
      await expectLater(c.devices(), throwsA(isA<ApiException>()));
      expect(c.paired, isFalse);
      expect(m.held, isNull);
    });

    test('restoring a backup that names another server', () async {
      final (c, settings, m, _) = await paired();
      await SettingsBackup(
        settings,
        forget: c.forget,
      ).restore({'server_url': 'https://new.example.org'});
      expect(m.held, isNull);
    });

    test('the app starting with no token', () async {
      SharedPreferences.setMockInitialValues(_server);
      final m = HeldMirror()
        ..held = (address: 'https://q.example.org', token: 'stale');
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
          mirror: m,
        ),
        clientFactory: FakeServer().factory,
        log: AppLog(),
      );
      await c.load();
      expect(m.held, isNull);
    });

    test('the app starting with a token hands it over', () async {
      SharedPreferences.setMockInitialValues(_server);
      final m = HeldMirror();
      final vault = MemoryTokenVault();
      await vault.write('tok-1234');
      final c = AppController(
        SettingsStore(await SharedPreferences.getInstance(), vault, mirror: m),
        clientFactory: FakeServer().factory,
        log: AppLog(),
      );
      await c.load();
      expect(m.held, (address: 'https://q.example.org', token: 'tok-1234'));
    });
  });

  group('NativeServerMirror (the channel)', () {
    const channel = MethodChannel(
      'io.github.aaronified.tippani/tippani_server',
    );
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return true;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'setServer carries the address and the token, clearServer nothing',
      () async {
        final m = NativeServerMirror();
        await m.set('https://q.example.org', 'tok');
        await m.clear();
        expect(calls.map((c) => c.method), ['setServer', 'clearServer']);
        expect(calls[0].arguments, {
          'address': 'https://q.example.org',
          'token': 'tok',
        });
        expect(calls[1].arguments, isNull);
      },
    );
  });
}
