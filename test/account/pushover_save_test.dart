// Pushover's Save on Account and alerts (finding A-01): a reader who has typed nothing finds Save off, and on once a
// switch or the user key differs from what the server keeps. Setup pairs with the fake server, whose answers are the
// saved settings.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/screens/account_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

void main() {
  testWidgets('Save is off with nothing changed, on after a change, and off '
      'again once the change is put back or saved', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late AppController controller;
    late SettingsStore settings;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      settings = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      controller = AppController(settings, clientFactory: FakeServer().factory);
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
    });
    await tester.pumpWidget(
      PrefsScope(
        source: PairedPreferences(controller, settings),
        child: MaterialApp(
          home: AccountScreen(account: PairedAccount(controller)),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    final save = find.widgetWithText(FilledButton, 'Save');
    bool ready() => tester.widget<FilledButton>(save).enabled;
    expect(ready(), isFalse, reason: 'nothing to save yet');

    final daily = find.text('Daily review is ready');
    await tester.tap(daily);
    await tester.pump();
    expect(ready(), isTrue);
    await tester.tap(daily);
    await tester.pump();
    expect(ready(), isFalse, reason: 'put back as it was');

    await tester.tap(daily);
    await tester.pump();
    await tester.tap(save);
    await settle();
    expect(find.text('Notification settings saved.'), findsOneWidget);
    expect(ready(), isFalse, reason: 'what is shown is what is saved');
  });
}
