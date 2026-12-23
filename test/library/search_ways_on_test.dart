import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

// A reader types into the Library's search words the Library does not hold. This knows the screen: what it says, what
// it offers, and what is shown after the offer is pressed.

void main() {
  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final lib = MemoryLibrary();
    final walden = await lib.addWork(const WorkDraft(title: 'Walden'));
    await lib.addWork(const WorkDraft(title: 'Nosferatu', kind: WorkKind.film));
    await lib.addQuote(
      QuoteDraft(text: 'The pond was deep.', workId: walden.id),
    );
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
  }

  Future<void> search(WidgetTester t, String words) async {
    await t.enterText(find.byType(TextField).first, words);
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
  }

  testWidgets('a book counts its quotes the way the app counts them', (
    t,
  ) async {
    await open(t);
    expect(find.text('1 quote'), findsOneWidget);
  });

  testWidgets('words that are in a quote and in no title lead to the quote', (
    t,
  ) async {
    await open(t);
    await search(t, 'pond');
    expect(find.text('Nothing matches “pond”.'), findsOneWidget);
    expect(find.text('Searched your books only.'), findsOneWidget);
    await t.tap(find.text('See 1 matching quote'));
    await t.pumpAndSettle();
    expect(find.text('The pond was deep.'), findsOneWidget);
  });

  testWidgets('a film searched for in the Library is one press away in the '
      'Catalogue', (t) async {
    await open(t);
    await search(t, 'nosferatu');
    await t.tap(find.text('See 1 title in the Catalogue'));
    await t.pumpAndSettle();
    expect(find.text('Catalogue'), findsOneWidget);
    expect(find.text('Nosferatu'), findsOneWidget);
    expect(find.textContaining('Nothing matches'), findsNothing);
  });
}
