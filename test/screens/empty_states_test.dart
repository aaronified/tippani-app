import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/screens/anthologies_screen.dart';
import 'package:tippani/screens/board_screen.dart';

import '../support/empty_state.dart';
import '../support/fake_anthologies.dart';
import '../support/memory_library.dart';

// A reader opens a page with nothing on it yet. Every such page says so the same way: a glyph, a title, and what to do
// about it, in the middle of the page. This knows the screen: the words, the glyph and where they are drawn.

void main() {
  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: home));
    await t.pumpAndSettle();
  }

  testWidgets('with no anthologies, the page says so and how to start one', (
    t,
  ) async {
    await show(t, AnthologiesScreen(service: FakeAnthologies()));
    expectEmptyState(
      t,
      'No anthologies yet.',
      hint: 'Press New anthology to start one.',
    );
  });

  testWidgets('an empty anthology says so and how to fill it', (t) async {
    final service = FakeAnthologies();
    final a = service.seed('Openings');
    await show(t, AnthologyScreen(service: service, id: a.id));
    expectEmptyState(
      t,
      'Nothing in this anthology yet.',
      hint: 'Open a quote and choose Add to anthology, or choose Fill from… in this anthology\'s menu.',
    );
  });

  testWidgets('an empty board says so and how to put a quote on it', (t) async {
    final lib = MemoryLibrary();
    final board = await lib.adoptBoard('Favourites', 'yellow', 1, 'h', {
      'id': 1,
      'name': 'Favourites',
      'description': '',
      'color': 'yellow',
      'image_path': '',
      'hidden': false,
      'pos': 0,
      'kind': 'plain',
      'languages': <String>[],
      'text_order': '',
    });
    await show(t, BoardScreen(store: lib, boardId: board.id));
    expectEmptyState(
      t,
      'No quotes on this board yet.',
      hint: 'File a standalone quote on it from the quote form.',
    );
  });

  testWidgets(
    'a search of the library that finds nothing, with no filter on, does not say to clear one',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final lib = MemoryLibrary();
      await lib.addWork(const WorkDraft(title: 'Walden'));
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store);
      await c.load();
      t.view.physicalSize = const Size(412, 860);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(store, controller: c, library: lib),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Boards'),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'zzzzqqq');
      await t.pumpAndSettle();
      // the search is named, and the shelf it looked on; one word cannot be made fewer
      expect(find.text('Nothing matches “zzzzqqq”.'), findsOneWidget);
      expect(find.text('Searched your books only.'), findsOneWidget);
      expect(find.textContaining('fewer words'), findsNothing);
      expect(find.textContaining('lear a filter'), findsNothing);
      // nothing anywhere: the way on is back to everything
      await t.tap(find.text('Clear the search'));
      await t.pumpAndSettle();
      expect(find.text('Walden'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'zzzz qqqq');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(
        find.text('Searched your books only. Try fewer words.'),
        findsOneWidget,
      );
    },
  );
}
