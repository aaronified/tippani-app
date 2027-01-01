import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/screens/admin_folders_screen.dart';
import 'package:tippani/screens/admin_sources_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_admin.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

// A KEY IS ONE ROW WHEREVER IT IS SHOWN (ADR-0167). A reader opens the phone's keys (Book and film lookups), the
// server's (Metadata sources) and the server's folders, and on each finds the name with what can be done to it in
// words on the same line, with nothing empty between them. This knows the words on the screen and where they are
// drawn; its setup gives the stand-in administrator a folder.

/// The words [button] on the card that holds [label].
Finder on(String label, String button) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Card)).first,
  matching: find.text(button),
);

/// [button] stands beside [label], not under it: their middles are on one line, give or take the second line of the
/// row.
void expectBeside(WidgetTester t, String label, String button) {
  final name = t.getRect(find.text(label));
  final press = t.getRect(on(label, button));
  expect(
    press.center.dy,
    inInclusiveRange(name.top, name.bottom + 28),
    reason: '$button is on the row of $label',
  );
  expect(press.left, greaterThan(name.right), reason: '$button is at the end');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openPhoneKeys(WidgetTester t, {double scale = 1}) async {
    t.view.physicalSize = const Size(412, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final controller = AppController(store);
    await t.runAsync(controller.load);
    await t.pumpWidget(
      TippaniApp(
        controller: controller,
        harness: Harness.fake(
          store,
          controller: controller,
          library: MemoryLibrary(),
          keys: SupplierKeys(controller, MemoryKeyVault()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await openSettingsEntry(t, 'Book and film lookups');
  }

  testWidgets('on the phone a key\'s Add stands on its row, with no empty '
      'band between the name and the button', (t) async {
    await openPhoneKeys(t);
    expectBeside(t, 'TMDB key', 'Add');
    final card = t.getRect(
      find
          .ancestor(of: find.text('TMDB key'), matching: find.byType(Card))
          .first,
    );
    expect(card.height, lessThan(90), reason: 'two lines and their padding');
  });

  testWidgets('at large text the button goes under the name, so the name '
      'is not squeezed into a column', (t) async {
    await openPhoneKeys(t, scale: 2);
    final name = t.getRect(find.text('TMDB key'));
    final press = t.getRect(on('TMDB key', 'Add'));
    expect(press.top, greaterThan(name.bottom));
  });

  testWidgets('the server\'s keys are the same rows: Add, then Replace and '
      'Clear once one is saved, and Clear asks first', (t) async {
    t.view.physicalSize = const Size(412, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final admin = FakeAdmin();
    await t.pumpWidget(MaterialApp(home: AdminSourcesScreen(service: admin)));
    await t.pumpAndSettle();
    expectBeside(t, 'TMDB key', 'Add');
    expect(on('TMDB key', 'Clear'), findsNothing);

    await t.tap(on('TMDB key', 'Add'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'abc123');
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    expect(admin.calls, contains('key tmdb_key=abc123'));
    expect(on('TMDB key', 'Replace'), findsOneWidget);
    expectBeside(t, 'TMDB key', 'Clear');

    await t.tap(on('TMDB key', 'Clear'));
    await t.pumpAndSettle();
    expect(
      find.text('It is cleared on the server too, for every account.'),
      findsOneWidget,
    );
    expect(admin.calls, isNot(contains('key tmdb_key=')));
    await t.tap(find.widgetWithText(FilledButton, 'Clear'));
    await t.pumpAndSettle();
    expect(admin.calls, contains('key tmdb_key='));
    expect(on('TMDB key', 'Add'), findsOneWidget);
  });

  testWidgets('a library folder\'s Remove is on its row and in the danger '
      'colour, as is the button that confirms it', (t) async {
    t.view.physicalSize = const Size(412, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final admin = FakeAdmin()
      ..mounts = [
        const MountInfo(id: 'books', label: 'Books', path: '/library/books'),
      ];
    await t.pumpWidget(MaterialApp(home: AdminFoldersScreen(service: admin)));
    await t.pumpAndSettle();
    expectBeside(t, 'Books', 'Remove');
    final context = t.element(find.text('Books'));
    final danger = Theme.of(context).colorScheme.error;
    Color? inkOf(Finder words) => t
        .widget<RichText>(
          find.descendant(of: words, matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color;
    expect(inkOf(on('Books', 'Remove')), danger);

    await t.tap(on('Books', 'Remove'));
    await t.pumpAndSettle();
    final yes = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Remove'),
    );
    expect(
      yes.style?.backgroundColor?.resolve(const {}),
      danger,
      reason: 'the button that takes the folder off says so by its colour',
    );
  });
}
