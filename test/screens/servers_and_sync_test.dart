import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/speech_models_admin_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/settings_nav.dart';
import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

/// "Servers and sync should be one option" (ADR-0079): the servers this phone talks to through the Tippani server sit on
/// one page with what keeps the phone and the server alike, and Audiobooks and voice keeps only listening.
void main() {
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(FakeListenBackend());
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
  });

  Future<void> open(WidgetTester t, {bool pair = true}) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    // a server with every feature a row opens, so no row is greyed out over what this file tests (ADR-0123)
    final server = FakeServer()..upToDate();
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    if (pair) await c.pair('ABCD2345', 'My phone');
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          listen: kit,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> openGroup(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.pumpAndSettle();
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  testWidgets('Settings has one group for servers and sync, and none called '
      'Sync and devices', (t) async {
    await open(t);
    expect(find.text('Connections'), findsOneWidget);
    expect(find.text('Sync and devices'), findsNothing);
  });

  testWidgets('the page lists the servers first, then what syncs and the '
      'paired phones', (t) async {
    await open(t);
    await openGroup(t, 'Connections');
    for (final row in ['Server and sync', 'Audiobookshelf', 'Grimmory']) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    final server = t.getTopLeft(find.text('Server and sync')).dy;
    expect(server, lessThan(t.getTopLeft(find.text('Grimmory')).dy));
    await openGroup(t, 'Server and sync');
    expect(find.text('Sync now'), findsOneWidget);
    expect(find.text('Paired devices'), findsOneWidget);
  });

  testWidgets('Audiobooks and voice keeps only listening: no server rows', (
    t,
  ) async {
    await open(t);
    await openGroup(t, 'Listening');
    expect(find.text('Read aloud'), findsOneWidget);
    expect(find.text('Grimmory'), findsNothing);
    expect(find.text('Server’s speech models'), findsNothing);
    expect(find.text('Audiobookshelf'), findsNothing);
  });

  testWidgets('the group is described by what it holds, and the listening '
      'group by listening', (t) async {
    await open(t);
    expect(find.textContaining('Audiobookshelf'), findsOneWidget);
    expect(find.text('Listening'), findsOneWidget);
  });

  testWidgets('the speech models row is there for everyone and opens its own '
      'screen, which says what only an admin can do', (t) async {
    await open(t);
    await openGroup(t, 'Listening');
    await pressText(t, 'Clips into words');
    await pressText(t, 'Server’s speech models');
    expect(find.byType(SpeechModelsAdminScreen), findsOneWidget);
  });

  testWidgets('a phone that is not paired shows what it showed before: the '
      'server rows are not there', (t) async {
    await open(t, pair: false);
    await openGroup(t, 'Connections');
    expect(find.text('Grimmory'), findsNothing);
    expect(find.text('Audiobookshelf'), findsNothing);
    await openGroup(t, 'Server and sync');
    expect(find.text('Paired devices'), findsNothing);
    await openGroup(t, 'Disconnect this phone');
    expect(find.text('Forget this server'), findsOneWidget);
  });

  testWidgets('Unpair this phone and Forget this server are drawn in the '
      'danger red, so they do not read as one more setting', (t) async {
    await open(t);
    await openGroup(t, 'Connections');
    await openGroup(t, 'Server and sync');
    await openGroup(t, 'Disconnect this phone');
    final red = Theme.of(t.element(find.text('Unpair this phone')))
        .colorScheme
        .error;
    for (final label in ['Unpair this phone', 'Forget this server']) {
      await t.ensureVisible(find.text(label));
      expect(t.widget<Text>(find.text(label)).style?.color, red, reason: label);
    }
  });
}
