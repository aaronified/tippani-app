// A page whose feature the server is too old for (finding A-09). A reader opens E-readers on a server without the
// setup: everybody reads the one sentence, and an admin is also given the way to Server updates, so the page is not
// a dead end for the one reader who can update. Setup pairs with a fake server that lacks the feature and opens the
// page itself: Settings greys the row to it on such a server, and the page is met when the server has not answered yet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/screens/koreader_setup_screen.dart';
import 'package:tippani/tools/koreader_service.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/widgets/server_too_old.dart';

import '../support/fake_admin.dart';
import '../support/fake_server.dart';

Future<void> _open(WidgetTester t, {required bool admin}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  // a server without the KOReader setup
  final server = FakeServer(admin: admin);
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final c = AppController(store, clientFactory: server.factory);
  await c.load();
  await c.pair('ABCD2345', 'My phone');
  await c.refresh();
  // the page as the app opens it, under the app's way to Server updates
  await t.pumpWidget(
    MaterialApp(
      builder: (context, page) => ServerUpdateScope(
        admin: FakeAdmin(),
        isAdmin: () => c.isAdmin,
        child: page!,
      ),
      home: KoreaderSetupScreen(service: PairedKoreader(c)),
    ),
  );
  await t.pumpAndSettle();
}

const _sentence = 'Update your Tippani server to 3.19 or newer.';

void main() {
  testWidgets('an admin is given the way to Server updates under the '
      'sentence, and it opens that page', (t) async {
    await _open(t, admin: true);
    expect(find.text(_sentence), findsOneWidget);
    final door = find.text('Server updates');
    expect(door, findsOneWidget);
    await t.tap(door);
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ShellAppBar),
        matching: find.text('Server updates'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a reader who is not an admin reads the sentence and is '
      'offered nothing they cannot do', (t) async {
    await _open(t, admin: false);
    expect(find.text(_sentence), findsOneWidget);
    expect(find.text('Server updates'), findsNothing);
  });
}
