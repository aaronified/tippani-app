// A page whose first read fails (finding A-17). An admin opens the server's log, or a reader their paired devices,
// with the server out of reach: the page shows the app's problem state with Try again, and pressing it once the server
// is back brings what was asked for. Setup pairs with a fake server and makes it unreachable.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/server_log_screen.dart';
import 'package:tippani/screens/devices_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

Future<(FakeServer, AppController)> _paired() async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer(admin: true);
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final c = AppController(store, clientFactory: server.factory);
  await c.load();
  await c.pair('ABCD2345', 'My phone');
  return (server, c);
}

void main() {
  testWidgets('Server log: a failed read offers Try again, which reads the '
      'log once the server is back', (t) async {
    final (server, c) = await _paired();
    server.logLines.add({
      'id': 1,
      'at': 1762400000000,
      'level': 'info',
      'code': '',
      'line': 'the server started',
    });
    server.unreachable = true;
    await t.pumpWidget(
      MaterialApp(
        home: ServerLogScreen(controller: c, share: (text, subject) async {}),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Could not reach the server.'), findsOneWidget);
    server.unreachable = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.textContaining('the server started'), findsOneWidget);
    expect(find.text('Could not reach the server.'), findsNothing);
  });

  testWidgets('Paired devices: a failed read offers Try again, which reads '
      'the devices once the server is back', (t) async {
    final (server, c) = await _paired();
    server.unreachable = true;
    await t.pumpWidget(MaterialApp(home: DevicesScreen(controller: c)));
    await t.pumpAndSettle();
    expect(find.textContaining('Could not load the devices'), findsOneWidget);
    expect(find.text('My phone'), findsNothing);
    server.unreachable = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('My phone'), findsOneWidget);
    expect(find.textContaining('Could not load the devices'), findsNothing);
  });
}
