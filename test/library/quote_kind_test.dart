import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';

import '../support/memory_library.dart';

/// A quote with no work holds every field; its kind only decides which are drawn. What a reader does: say what kind
/// of thing it is, fill what that kind asks for, change the kind, and find nothing lost when they change it back.
void main() {
  late MemoryLibrary lib;
  late Quote quote;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    lib = MemoryLibrary();
    quote = await lib.addQuote(
      const QuoteDraft(text: 'Simplify, simplify.', speaker: 'Thoreau'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteScreen(store: lib, quoteId: quote.id, picker: _NoPicker()),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  Future<void> setKind(WidgetTester tester, String kind) async {
    await tester.tap(find.byTooltip('Edit Kind'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kind));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save Kind'));
    await tester.pumpAndSettle();
  }

  Future<void> change(WidgetTester tester, String field, String text) async {
    await tester.tap(find.byTooltip('Edit $field'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip('Save $field'));
    await tester.pumpAndSettle();
  }

  testWidgets('a quote with no kind says so, and asks for everything', (
    tester,
  ) async {
    await open(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('quote-kind')),
        matching: find.text('not said'),
      ),
      findsOneWidget,
    );
    for (final f in ['Region', 'To', 'Source title', 'Page', 'Source author']) {
      expect(find.byTooltip('Edit $f'), findsOneWidget, reason: f);
    }
  });

  testWidgets('a letter asks who it was to, and a proverb does not', (
    tester,
  ) async {
    await open(tester);
    await setKind(tester, 'Letter');
    expect(find.byTooltip('Edit To'), findsOneWidget);
    expect(find.byTooltip('Edit Region'), findsNothing);
    expect((await lib.quote(quote.id))!.kindFields.kind, 'letter');
    await setKind(tester, 'Proverb');
    expect(find.byTooltip('Edit To'), findsNothing);
    expect(find.byTooltip('Edit Region'), findsOneWidget);
  });

  testWidgets('changing the kind by mistake loses nothing', (tester) async {
    await open(tester);
    await setKind(tester, 'Letter');
    await change(tester, 'To', 'Theo');
    await setKind(tester, 'Proverb');
    expect(
      find.text('Theo'),
      findsNothing,
      reason: 'a proverb has no addressee',
    );
    // the speaker is dropped from a proverb's page as well, and kept
    expect(find.byTooltip('Edit Speaker'), findsNothing);
    final kept = (await lib.quote(quote.id))!;
    expect(kept.kindFields.recipient, 'Theo');
    expect(kept.speaker, 'Thoreau');
    await setKind(tester, 'Letter');
    expect(find.text('Theo'), findsOneWidget);
    expect(find.text('Thoreau'), findsWidgets);
  });

  testWidgets(
    'a date is a year, a year and month, or a day, and can be circa',
    (tester) async {
      await open(tester);
      await setKind(tester, 'Essay');
      await tester.tap(find.byTooltip('Edit Date'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'last spring');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
        reason: 'words cannot be typed',
      );
      await tester.enterText(find.byType(TextField), '31/02/1854');
      await tester.pump();
      await tester.tap(find.byTooltip('Save Date'));
      await tester.pumpAndSettle();
      expect(find.text('February 1854 has no day 31.'), findsOneWidget);
      expect(find.byTooltip('Save Date'), findsOneWidget, reason: 'stays open');
      await tester.enterText(find.byType(TextField), '1854-08');
      await tester.pump();
      await tester.tap(find.byTooltip('Save Date'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Circa'));
      await tester.pump();
      await tester.tap(find.byTooltip('Save Date'));
      await tester.pumpAndSettle();
      final k = (await lib.quote(quote.id))!.kindFields;
      expect(k.occasionDate, '1854-08');
      expect(k.occasionCirca, isTrue);
    },
  );
}

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}
