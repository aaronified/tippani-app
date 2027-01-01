// The filters over the quotes on a small phone (finding A-08, ADR-0171). A reader opens the boards, goes to Quotes and
// scrolls: the filters leave with the quotes, the search stays, and a filter that finds nothing can still be taken off.
// Setup saves quotes through the library, as a reader's phone would hold them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

void main() {
  testWidgets('on a small phone the filters scroll away with the quotes and '
      'the search stays; a filter that finds nothing stays in reach', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final library = MemoryLibrary();
    for (var i = 0; i < 12; i++) {
      await library.addQuote(
        QuoteDraft(text: 'A line worth keeping, number $i of them all.'),
      );
    }
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(store, controller: c, library: library),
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
    final favourites = find.text('Favourites');
    for (var i = 0; i < 3 && favourites.evaluate().isEmpty; i++) {
      await t.tap(find.byTooltip('Next board'));
      await t.pumpAndSettle();
    }
    final search = find.text('Search words and names');
    expect(favourites.hitTestable(), findsOneWidget);
    final box = t.getRect(search);

    await t.dragFrom(const Offset(180, 500), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(
      favourites.hitTestable(),
      findsNothing,
      reason: 'gone with the list',
    );
    expect(t.getRect(search), box, reason: 'the search stays where it was');

    // back at the top, a filter that finds nothing leaves the filters in reach to take it off
    await t.dragFrom(const Offset(180, 300), const Offset(0, 600));
    await t.pumpAndSettle();
    await t.tap(favourites);
    await t.pumpAndSettle();
    expect(find.textContaining('A line worth keeping'), findsNothing);
    expect(favourites.hitTestable(), findsOneWidget);
    await t.tap(favourites);
    await t.pumpAndSettle();
    expect(find.textContaining('A line worth keeping'), findsWidgets);
  });
}
