import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

/// What a work's page leaves out, and what it does not pretend: no "0" where there is nothing, and no "Not started"
/// for a status the app has no word for.
void main() {
  Future<MemoryLibrary> open(
    WidgetTester tester,
    WorkDraft draft, {
    WorkDetails? details,
    int quotes = 0,
  }) async {
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final w = await lib.addWork(draft);
    if (details != null) await lib.setWorkDetails(w.id, details);
    for (var i = 0; i < quotes; i++) {
      await lib.addQuote(QuoteDraft(text: 'line $i', workId: w.id));
    }
    await tester.pumpWidget(
      MaterialApp(
        home: WorkScreen(store: lib, workId: w.id, picker: NoPicker()),
      ),
    );
    await tester.pumpAndSettle();
    return lib;
  }

  testWidgets('a year of 0 is no year: the page says "not said", not "0"', (
    tester,
  ) async {
    await open(tester, const WorkDraft(title: 'The Year Zero Book', year: 0));
    expect(find.text('Book · 0'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('work-empty-fields')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('work-year')),
        matching: find.text('not said'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a status the app has no word for is written out as words, '
      'not as Not started', (tester) async {
    await open(
      tester,
      const WorkDraft(title: 'Walden'),
      details: const WorkDetails(status: 'want-to-read-later'),
    );
    expect(find.text('Want to read later'), findsOneWidget);
    expect(find.text('Not started'), findsNothing);
  });

  testWidgets('a work with quotes and no favourites does not count "0 '
      'favourites"', (tester) async {
    await open(tester, const WorkDraft(title: 'Walden'), quotes: 2);
    expect(find.text('Read 2 quotes'), findsOneWidget);
    expect(find.textContaining('0 favourites'), findsNothing);
  });

  testWidgets('a long title in Details goes under its label across the card, '
      'not a word at a time down its end', (tester) async {
    const title = 'Status: want-to-read-later and a good deal more besides';
    await open(tester, const WorkDraft(title: title));
    final row = find.byKey(const ValueKey('work-title'));
    final label = tester.getRect(
      find.descendant(of: row, matching: find.text('Title')),
    );
    final value = tester.getRect(
      find.descendant(of: row, matching: find.text(title)),
    );
    expect(value.top, greaterThanOrEqualTo(label.bottom));
  });
}
