// The keys screen as a reader reaches and uses it (ADR-0155): from Settings, with no server and with one.
//
// Declared exception: the paired case arranges the server's answers for the two routes of its contract.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

Future<void> open(WidgetTester t, {FakeServer? server}) async {
  t.view.physicalSize = const Size(800, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({
    if (server != null) 'server_url': 'https://q.example.org',
  });
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = server == null
      ? AppController(store)
      : AppController(store, clientFactory: server.factory);
  final keys = SupplierKeys(controller, MemoryKeyVault());
  await t.runAsync(() async {
    await controller.load();
    if (server != null) await controller.pair('ABCD2345', 'My phone');
  });
  await t.pumpWidget(
    TippaniApp(
      controller: controller,
      harness: Harness.fake(
        store,
        controller: controller,
        library: MemoryLibrary(),
        keys: keys,
      ),
    ),
  );
  await t.pumpAndSettle();
  await openSettingsEntry(t, 'Book and film lookups');
}

/// The card that holds [label], so its own buttons are pressed.
Finder on(String label, String button) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.text(button),
);

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'with no server a key is typed, shown as saved and never printed, '
    'then cleared after asking',
    (t) async {
      await open(t);
      expect(
        find.textContaining('These keys stay on this phone.'),
        findsOneWidget,
      );
      expect(on('TMDB key', 'Not set'), findsOneWidget);
      expect(on('TMDB key', 'Clear'), findsNothing);

      await press(t, on('TMDB key', 'Add'));
      await t.enterText(find.byType(TextField), 'abc-secret-123');
      await press(t, find.widgetWithText(FilledButton, 'Save'));
      expect(on('TMDB key', 'Saved'), findsOneWidget);
      expect(find.textContaining('abc-secret-123'), findsNothing);

      // Replace starts empty, and saving nothing keeps what there is
      await press(t, on('TMDB key', 'Replace'));
      expect(find.textContaining('abc-secret-123'), findsNothing);
      await press(t, find.widgetWithText(FilledButton, 'Save'));
      expect(on('TMDB key', 'Saved'), findsOneWidget);

      await press(t, on('TMDB key', 'Clear'));
      expect(find.text('It is removed from this phone.'), findsOneWidget);
      await press(t, find.widgetWithText(FilledButton, 'Clear'));
      expect(on('TMDB key', 'Not set'), findsOneWidget);

      // the domain is not a secret, and is shown
      await press(t, on('Amazon domain', 'Add'));
      await t.enterText(find.byType(TextField), 'co.uk');
      await press(t, find.widgetWithText(FilledButton, 'Save'));
      expect(on('Amazon domain', 'co.uk'), findsOneWidget);

      final scrape = find.byType(Switch);
      await press(t, scrape);
      expect(t.widget<Switch>(scrape).value, isTrue);
    },
  );

  testWidgets(
    'a reader who is not an admin is told the keys stay on the phone',
    (t) async {
      await open(t, server: FakeServer(admin: false));
      expect(find.text('These keys stay on this phone.'), findsOneWidget);
    },
  );

  testWidgets('an admin sees the server\'s keys, and the ones built in', (
    t,
  ) async {
    final server = FakeServer(admin: true)..features.add('metadata-key-values');
    server.extra = (req, path) async => path == '/admin/metadata-keys/values'
        ? server.json({
            'tmdb_key': 'servers-key',
            'default': {'tvdb_key': 'built-in-key'},
          })
        : null;
    await open(t, server: server);
    expect(find.textContaining('shared by every account'), findsOneWidget);
    expect(on('TMDB key', 'Saved'), findsOneWidget);
    expect(on('TheTVDB key', 'Built in'), findsOneWidget);
    expect(find.textContaining('servers-key'), findsNothing);
    expect(find.textContaining('built-in-key'), findsNothing);
  });
}
