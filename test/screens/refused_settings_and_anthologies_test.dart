import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/anthologies/offline_anthologies.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/harness/version.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';

// A setting or an anthology change made with no server, which the server then would not take (issue #418): Home says
// so, as it does for the other refused changes (ADR-0150). The app is opened as `main` opens it, and what is checked is
// what Home shows.

void main() {
  late FakeServer server;
  late AppController controller;
  late SettingsStore store;
  late Harness harness;

  Future<void> boot(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      await store.setLastSeenVersion(appVersion);
      server = FakeServer();
      controller = AppController(store, clientFactory: server.factory);
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
    });
  }

  Future<void> open(WidgetTester t) async {
    harness = Harness.open(store, controller, library: MemoryLibrary());
    await t.pumpWidget(
      TippaniApp(key: UniqueKey(), controller: controller, harness: harness),
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    harness.auto?.dispose();
    await t.pump(const Duration(seconds: 30));
  }

  /// Makes [changes] with no server, lets [there] happen on it meanwhile, then sends what waits.
  Future<void> offline(
    WidgetTester t,
    Future<void> Function() changes, {
    void Function()? there,
  }) async {
    await t.runAsync(() async {
      server.unreachable = true;
      await changes();
      there?.call();
      server.unreachable = false;
      await (harness.prefs! as PairedPreferences).flush();
      await (harness.anthologies! as OfflineAnthologies).flush();
    });
    await t.pumpAndSettle();
  }

  testWidgets('a setting changed elsewhere meanwhile is told, and the phone '
      'shows the value that was kept', (t) async {
    await boot(t);
    await open(t);
    await t.runAsync(() => harness.prefs!.save({'srDaily': 8}));
    await offline(
      t,
      () => harness.prefs!.save({'srDaily': 10}),
      there: () => server.prefs['srDaily'] = 12,
    );

    expect(find.text('A change to your settings'), findsOneWidget);
    expect(
      find.text(
        'The settings had since been changed somewhere else, so those were kept.',
      ),
      findsOneWidget,
    );
    expect(harness.prefs!.prefs.srDaily, 12);
    await close(t);
  });

  testWidgets('a setting the server will not take is told with its reason, and '
      'is still there when the app is opened again', (t) async {
    await boot(t);
    await open(t);
    await offline(t, () => harness.prefs!.save({'srDaily': 99}));
    const why = 'The server said: srDaily must be between 5 and 20';
    expect(find.text('A change to your settings'), findsOneWidget);
    expect(find.text(why), findsOneWidget);
    expect(harness.prefs!.prefs.srDaily, isNot(99));

    await close(t);
    await open(t);
    expect(find.text(why), findsOneWidget);
    await close(t);
  });

  testWidgets('a setting the server already has is not told as refused', (
    t,
  ) async {
    await boot(t);
    await open(t);
    await offline(
      t,
      () => harness.prefs!.save({'srDaily': 10}),
      there: () => server.prefs['srDaily'] = 10,
    );
    expect(find.textContaining('not taken'), findsNothing);
    await close(t);
  });

  testWidgets('a refused anthology change is told on Home with a message, and '
      'is still there when the app is opened again', (t) async {
    await boot(t);
    await open(t);
    // the fake server takes no new anthology, so the one waiting is refused
    await offline(t, () => harness.anthologies!.create('Proverbs', ''));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();

    expect(find.text('Starting the anthology “Proverbs”'), findsOneWidget);
    expect(find.textContaining('Home says which'), findsOneWidget);

    await close(t);
    await open(t);
    expect(find.text('Starting the anthology “Proverbs”'), findsOneWidget);
    await close(t);
  });
}
