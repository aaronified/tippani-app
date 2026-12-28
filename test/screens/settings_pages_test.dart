import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/screens/admin_screen.dart';
import 'package:tippani/screens/theme_colours_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/theme/theme_choice.dart';

import '../support/fake_admin.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

// A reader goes through Settings on a phone: the hub and the pages behind it. This knows the screen: the words and
// icons on it and where they are drawn.

/// The groups a phone with no server is offered.
const _groups = [
  'Library tools',
  'Reading & review',
  'Look & language',
  'Connections',
  'Backup, updates & help',
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openApp(WidgetTester t, {double height = 900}) async {
    t.view.physicalSize = Size(412, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(store, controller: c, library: MemoryLibrary()),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder tab() => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text('Settings'),
  );

  /// The words 'Settings' on the page itself, not the ones under the tab's icon.
  Finder title() => find.byElementPredicate(
    (e) =>
        e.widget is Text &&
        (e.widget as Text).data == 'Settings' &&
        e.findAncestorWidgetOfExactType<NavigationBar>() == null,
  );

  testWidgets('the Settings title stays in its bar while the hub scrolls', (
    t,
  ) async {
    await openApp(t, height: 520);
    await t.tap(tab());
    await t.pumpAndSettle();
    final at = t.getTopLeft(title());
    final card = t.getTopLeft(find.byType(Card).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.byType(Card).first).dy,
      lessThan(card.dy),
      reason: 'the page did scroll',
    );
    expect(title(), findsOneWidget);
    expect(t.getTopLeft(title()), at);
  });

  testWidgets(
    'every row of a settings list has the same room above and below its words, one line or several',
    (t) async {
      await openApp(t, height: 2400);
      await openSettingsGroup(t, 'Backup, updates & help');
      final rows = find.byType(ListTile);
      expect(rows, findsAtLeastNWidgets(5));
      for (final e in rows.evaluate()) {
        final row = find.byElementPredicate((x) => x == e);
        final tile = e.widget as ListTile;
        final top = find.descendant(
          of: row,
          matching: find.byWidget(tile.title!),
        );
        final last = find.descendant(
          of: row,
          matching: find.byWidget(tile.subtitle ?? tile.title!),
        );
        final above = t.getTopLeft(top).dy - t.getTopLeft(row).dy;
        final below = t.getBottomLeft(row).dy - t.getBottomLeft(last).dy;
        final name = (tile.title! as Text).data;
        expect(above, greaterThanOrEqualTo(16), reason: 'above $name');
        expect(below, greaterThanOrEqualTo(16), reason: 'below $name');
      }
    },
  );

  testWidgets('each settings row explains itself in one short line', (t) async {
    await openApp(t, height: 2400);
    void check(String page) {
      final rows = find.byType(ListTile).evaluate();
      for (final e in rows) {
        final sub = (e.widget as ListTile).subtitle;
        if (sub is! Text || sub.data == null) continue;
        for (final line in sub.data!.split('\n')) {
          expect(line.length, lessThanOrEqualTo(52), reason: '$page: $line');
          expect(line, isNot(endsWith('.')), reason: '$page: $line');
        }
      }
    }

    await t.tap(tab());
    await t.pumpAndSettle();
    check('the hub');
    for (final group in _groups) {
      await openSettingsGroup(t, group);
      check(group);
      // a group a phone with no server is not offered was never left the hub
      if (find.byType(BackButton).evaluate().isNotEmpty) {
        await t.pageBack();
        await t.pumpAndSettle();
      }
    }
  });

  testWidgets(
    'every row of About and updates has a line under it and leads somewhere',
    (t) async {
      await openApp(t, height: 1800);
      await openSettingsGroup(t, 'Backup, updates & help');
      final rows = find.byType(ListTile);
      expect(rows, findsAtLeastNWidgets(5));
      for (final e in rows.evaluate()) {
        final tile = e.widget as ListTile;
        final name = (tile.title! as Text).data;
        expect(tile.subtitle, isNotNull, reason: '$name has no line under it');
        // the app's update is done on its own row, by the button at its end
        if (tile.trailing is FilledButton) continue;
        expect(
          find.descendant(
            of: find.byElementPredicate((x) => x == e),
            matching: find.byIcon(Ti.chevronRight),
          ),
          findsOneWidget,
          reason: '$name has no chevron',
        );
      }
      // what the licences row used to print is on the page it opens
      expect(find.textContaining('GPL-3.0'), findsNothing);
      await t.tap(find.text('About and licences'));
      await t.pumpAndSettle();
      expect(find.textContaining('GPL-3.0'), findsOneWidget);
      expect(find.textContaining('Tabler Icons'), findsOneWidget);
    },
  );

  testWidgets('Server admin lists the people, then the server', (t) async {
    t.view.physicalSize = const Size(412, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: AdminScreen(service: FakeAdmin())));
    await t.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(2));
    final at = [
      for (final words in [
        'Users',
        'Library folders',
        'Rebuild the search index',
      ])
        t.getTopLeft(find.text(words)).dy,
    ];
    expect(at, [...at]..sort());
  });

  testWidgets(
    'App colours puts its choices on cards, and each says whether it is the one in force',
    (t) async {
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final semantics = t.ensureSemantics();
      final choice = ThemeChoice(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
      );
      await t.pumpWidget(MaterialApp(home: ThemeColoursScreen(choice: choice)));
      await t.pumpAndSettle();

      void inForce(String id) {
        final rows = find.byType(ListTile).evaluate().toList();
        expect(rows.length, greaterThan(3));
        for (final e in rows) {
          final row = find.byElementPredicate((x) => x == e);
          expect(
            find.ancestor(of: row, matching: find.byType(Card)),
            findsOneWidget,
          );
          final chosen = e.widget.key == ValueKey('theme-$id');
          expect(
            find.descendant(
              of: row,
              matching: find.byIcon(chosen ? Ti.circleCheckFilled : Ti.circle),
            ),
            findsOneWidget,
            reason: '${e.widget.key}',
          );
          expect(
            t.getSemantics(row),
            isSemantics(hasCheckedState: true, isChecked: chosen),
          );
        }
      }

      inForce('system');
      await t.tap(find.text('Forest'));
      await t.pumpAndSettle();
      inForce('forest');
      semantics.dispose();
    },
  );
}
