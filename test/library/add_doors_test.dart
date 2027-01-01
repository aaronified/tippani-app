import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/add_kind.dart';
import 'package:tippani/screens/quote_form_screen.dart';

import '../support/memory_library.dart';

Future<MemoryLibrary> open(WidgetTester tester, AddKind kind) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final lib = MemoryLibrary();
  await lib.addWork(const WorkDraft(title: 'Walden', kind: WorkKind.book));
  await tester.pumpWidget(
    MaterialApp(
      home: QuoteFormScreen(store: lib, kind: kind),
    ),
  );
  await tester.pumpAndSettle();
  return lib;
}

void main() {
  testWidgets(
    'a line from a book has the work\'s fields, not a standalone quote\'s',
    (tester) async {
      await open(tester, AddKind.book);
      expect(find.text('No work (a standalone quote)'), findsNothing);
      expect(find.widgetWithText(TextField, 'Speaker'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Occasion'), findsNothing);
      expect(find.widgetWithText(TextField, 'Region'), findsNothing);
    },
  );

  testWidgets('a quote from anywhere keeps the standalone fields', (
    tester,
  ) async {
    await open(tester, AddKind.loose);
    expect(find.text('No work (a standalone quote)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Region'), findsOneWidget);
  });

  testWidgets('a line from a book is not saved until a work is chosen', (
    tester,
  ) async {
    final lib = await open(tester, AddKind.book);
    await tester.enterText(
      find.widgetWithText(TextField, 'The words'),
      'I went to the woods.',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Choose the work this line is from.'), findsOneWidget);
    expect(await lib.quotes(), isEmpty);
  });
}
