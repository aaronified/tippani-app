import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_form_screen.dart';

import '../support/memory_library.dart';

/// A reader adds a quote of its own and says what kind of thing it is. The form then asks only for what that kind
/// has, keeps what was typed for the other kinds, and saves all of it.
void main() {
  late MemoryLibrary lib;

  Future<void> open(WidgetTester tester, {Quote? quote}) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    lib = MemoryLibrary();
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteFormScreen(store: lib, quote: quote),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> kind(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(const ValueKey('form-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  Finder box(String label) => find.widgetWithText(TextField, label);

  testWidgets('a letter asks who it was to, and a proverb asks for a region', (
    tester,
  ) async {
    await open(tester);
    await kind(tester, 'Letter');
    expect(box('To'), findsOneWidget);
    expect(box('Region'), findsNothing);
    await kind(tester, 'Proverb');
    expect(box('To'), findsNothing);
    expect(box('Region'), findsOneWidget);
  });

  testWidgets('changing the kind loses nothing, and everything is saved', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(box('The words'), 'Dear Theo,');
    await kind(tester, 'Letter');
    await tester.enterText(box('To'), 'Theo');
    await kind(tester, 'Proverb');
    await tester.enterText(box('Region'), 'Bengal');
    await kind(tester, 'Letter');
    expect(tester.widget<TextField>(box('To')).controller!.text, 'Theo');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final k = (await lib.quotes()).single.kindFields;
    expect((k.kind, k.recipient, k.region), ('letter', 'Theo', 'Bengal'));
  });

  testWidgets('a date that is not a year, month or day is refused', (
    tester,
  ) async {
    await open(tester);
    await kind(tester, 'Letter');
    await tester.enterText(box('The words'), 'Dear Theo,');
    await tester.enterText(box('Date'), 'last spring');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await lib.quotes(), isEmpty);
    await tester.enterText(box('Date'), '1888-10');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await lib.quotes()).single.kindFields.occasionDate, '1888-10');
  });
}
