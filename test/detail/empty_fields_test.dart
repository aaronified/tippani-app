import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

/// An empty field says one thing, the same way, on every row: a muted "not said" that cannot be read as a value.
void main() {
  Finder inRow(String key, String text) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));

  testWidgets('an empty year reads "not said" in the same size as an empty '
      'language', (tester) async {
    await WorkPageRig.open(tester);
    await WorkPageRig.showEmptyFields(tester);
    final year = tester.getSize(inRow('work-year', 'not said'));
    final language = tester.getSize(inRow('work-language', 'not said'));
    expect(year.height, language.height);
  });

  testWidgets('a work with no author has a row that says Author is not said', (
    tester,
  ) async {
    await WorkPageRig.open(tester);
    expect(inRow('work-creator', 'Author'), findsOneWidget);
    expect(inRow('work-creator', 'not said'), findsOneWidget);
  });

  testWidgets('an empty description being edited is bare: no "not said" to '
      'type over', (tester) async {
    await WorkPageRig.open(tester);
    await tester.tap(find.byTooltip('Edit Description'));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('work-description'));
    expect(
      find.descendant(of: row, matching: find.byType(TextField)),
      findsOneWidget,
    );
    expect(inRow('work-description', 'not said'), findsNothing);
  });

  testWidgets('a work with no status shows Status as an outline, not a filled '
      'value', (tester) async {
    await WorkPageRig.open(tester);
    final pill = tester.widget<Material>(
      find.byKey(const ValueKey('shelf-button')),
    );
    expect(pill.color, Colors.transparent);
  });

  testWidgets('a quote with no kind or date says "not said" for both, never '
      'the date\'s typing hint', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final q = await lib.addQuote(const QuoteDraft(text: 'Simplify.'));
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteScreen(store: lib, quoteId: q.id, picker: NoPicker()),
      ),
    );
    await tester.pumpAndSettle();
    expect(inRow('quote-kind', 'not said'), findsOneWidget);
    expect(inRow('quote-when', 'not said'), findsOneWidget);
    expect(find.text('2024, 2024-05 or 2024-05-17'), findsNothing);
    expect(find.text('(not set)'), findsNothing);
  });
}
