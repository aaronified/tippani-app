import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/screens/translate_switch.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

/// An admin opens Settings > Translation, switches it on, and the server then advertises it. Nothing can be switched on
/// where no engine is installed.
void main() {
  Future<(AppController, FakeServer)> open(
    WidgetTester tester, {
    required bool installed,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'server_url': 'https://q.example'});
    final server = FakeServer(admin: true, revision: 19)
      ..translateInstalled = installed;
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    await c.refresh();
    await c.pair('ABCD2345', 'My phone');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [TranslateSwitch(controller: c)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (c, server);
  }

  testWidgets('it is off, and switching it on makes the server offer it', (
    tester,
  ) async {
    final (c, server) = await open(tester, installed: true);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(c.check?.capabilities?.has('translate'), isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(server.translateOn, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(c.check?.capabilities?.has('translate'), isTrue);
  });

  testWidgets('with no engine installed it says so and cannot be switched', (
    tester,
  ) async {
    final (_, server) = await open(tester, installed: false);
    expect(find.textContaining('TIPPANI_TRANSLATE_COMMAND'), findsOneWidget);
    await tester.tap(find.byType(Switch), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(server.translateOn, isFalse);
  });
}
