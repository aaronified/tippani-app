import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

// The first screen of Settings, on a phone with no server: the search over everything, and the tools a press away
// (ADR-0162). This knows the screen: the words on it, and the keys of the search's result rows, which carry the same
// words as the pages they lead to.

void main() {
  sqfliteFfiInit();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 1400);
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
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await t.pumpAndSettle();
  }

  /// The search reads its words and builds its index off the test's clock.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await t.pumpAndSettle();
    }
  }

  final field = find.byType(SearchBar);

  testWidgets('the search offers the problems, and a chip answers one', (
    t,
  ) async {
    await open(t);
    await t.tap(field);
    await settle(t);
    expect(find.text('Or start from the problem:'), findsOneWidget);
    // a phone with no server is offered no text size and no bin, so neither problem is offered
    expect(find.text('Text too small'), findsNothing);
    expect(find.text('Deleted by mistake'), findsNothing);
    await t.tap(find.text('Dark mode'));
    await settle(t);
    expect(find.byKey(const ValueKey('found-light_dark')), findsOneWidget);
  });

  testWidgets(
    'typing finds a setting, and its result opens the page it is on',
    (t) async {
      await open(t);
      await t.enterText(field, 'ট্যাগ');
      await settle(t);
      await t.tap(find.byKey(const ValueKey('found-tags')));
      await t.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-mark')), findsOneWidget);
      expect(find.text('Organise'.toUpperCase()), findsOneWidget);
    },
  );

  testWidgets('nothing found says so, and the cross brings the screen back', (
    t,
  ) async {
    await open(t);
    await t.enterText(field, 'zzzz');
    await settle(t);
    expect(find.textContaining('Nothing matches'), findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));
    await t.pumpAndSettle();
    expect(find.text('Library tools'), findsOneWidget);
    expect(find.textContaining('Nothing matches'), findsNothing);
  });

  testWidgets('a tile goes straight to its tool, and All to the whole part', (
    t,
  ) async {
    await open(t);
    await t.tap(find.text('Tags'));
    await t.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Library tools'));
    await t.pumpAndSettle();
    expect(find.text('Organise'.toUpperCase()), findsOneWidget);
  });
}
