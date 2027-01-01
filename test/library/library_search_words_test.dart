// Knows: the Library search box reads its words like the Search page does: every word must match, a quoted run is a
// phrase, and when nothing matches it tries once more with the typos corrected and says so in one line.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_screen.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final lib = MemoryLibrary();
  await lib.addQuote(const QuoteDraft(text: 'alpha one'));
  await lib.addQuote(const QuoteDraft(text: 'beta two'));
  await lib.addQuote(const QuoteDraft(text: 'the road not taken'));
  await tester.pumpWidget(
    MaterialApp(
      home: LibraryScreen(store: lib, picker: _Picker()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  // the box searches once the reader pauses
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

Finder _shown(String text) => find.textContaining(text, findRichText: true);

void main() {
  testWidgets('words are found in any order, and all of them are needed', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'two bet');
    expect(_shown('beta two'), findsOneWidget);
    expect(_shown('alpha one'), findsNothing);
    await _type(tester, 'two alpha');
    expect(find.text('Nothing matches “two alpha”.'), findsOneWidget);
  });

  testWidgets('a quoted run is one phrase', (tester) async {
    await _open(tester);
    await _type(tester, '"road not"');
    expect(_shown('the road not taken'), findsOneWidget);
    await _type(tester, '"not road"');
    expect(find.text('Nothing matches “"not road"”.'), findsOneWidget);
  });

  testWidgets(
    'a typo finds nothing at first, then the corrected words, and says so',
    (tester) async {
      await _open(tester);
      await _type(tester, 'alpa');
      expect(_shown('alpha one'), findsOneWidget);
      expect(
        find.textContaining('Showing results for', findRichText: true),
        findsOneWidget,
      );
      expect(find.widgetWithText(InkWell, 'alpha'), findsOneWidget);
    },
  );

  testWidgets('"Search instead for" shows the typed words alone', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'alpa');
    await tester.tap(find.widgetWithText(InkWell, 'alpa'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches “alpa”.'), findsOneWidget);
    expect(find.textContaining('Showing results for'), findsNothing);
  });

  testWidgets('pressing the corrected word puts it in the box', (tester) async {
    await _open(tester);
    await _type(tester, 'alpa');
    await tester.tap(find.widgetWithText(InkWell, 'alpha'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'alpha'), findsOneWidget);
    expect(find.textContaining('Showing results for'), findsNothing);
    expect(_shown('alpha one'), findsOneWidget);
  });

  testWidgets('words that are right show no correction line', (tester) async {
    await _open(tester);
    await _type(tester, 'alpha');
    expect(find.textContaining('Showing results for'), findsNothing);
  });

  testWidgets('words no library word is near find nothing, with no line', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'zzzzzz');
    expect(find.text('Nothing matches “zzzzzz”.'), findsOneWidget);
    expect(find.textContaining('Showing results for'), findsNothing);
  });
}
