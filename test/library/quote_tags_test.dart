import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

void main() {
  Future<void> open(WidgetTester tester, List<String> tags) async {
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final q = await lib.addQuote(QuoteDraft(text: 'Simplify.', tags: tags));
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteScreen(store: lib, quoteId: q.id, picker: NoPicker()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a quote\'s tags sit under their label across the whole card', (
    tester,
  ) async {
    await open(tester, ['tag-number-one', 'tag-number-two']);
    final label = tester.getRect(find.text('Tags'));
    final first = tester.getRect(find.text('#tag-number-one'));
    expect(first.top, greaterThanOrEqualTo(label.bottom));
    expect(first.left, lessThan(label.right));
  });

  testWidgets('forty tags show the first few, and Show more opens the rest', (
    tester,
  ) async {
    await open(tester, [for (var i = 1; i <= 40; i++) 'tag$i']);
    expect(find.text('#tag1'), findsOneWidget);
    expect(find.text('#tag40'), findsNothing);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('#tag40'), findsOneWidget);
  });
}
