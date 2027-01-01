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
    // the Kind field, by the name it wears like From and Board beside it
    await tester.tap(find.text('Kind'));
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
    await tester.tap(find.byTooltip('Save'));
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
    expect(
      tester.widget<TextField>(box('Date')).controller!.text,
      isEmpty,
      reason: 'words cannot be typed',
    );
    await tester.enterText(box('Date'), '31/02/1888');
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(await lib.quotes(), isEmpty);
    await tester.enterText(box('Date'), '1888-10');
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect((await lib.quotes()).single.kindFields.occasionDate, '1888-10');
  });

  testWidgets('editing a quote keeps its delete away from Save, at the foot of '
      'the form, and it still deletes', (tester) async {
    final seed = MemoryLibrary();
    final q = await seed.addQuote(const QuoteDraft(text: 'Call me Ishmael.'));
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuoteFormScreen(store: seed, quote: q),
      ),
    );
    await tester.pumpAndSettle();
    // nothing that deletes sits in the bar beside Save
    final bar = find.byType(AppBar);
    expect(
      find.descendant(of: bar, matching: find.byTooltip('Delete')),
      findsNothing,
    );
    final delete = find.text('Delete this quote');
    expect(delete, findsOneWidget);
    expect(
      tester.getTopLeft(delete).dy,
      greaterThan(tester.getTopLeft(find.text('Favourite')).dy),
    );
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await seed.quotes(), isEmpty);
  });

  testWidgets('a colour nobody renamed is offered by its name, not by the word '
      'the app stores for it', (tester) async {
    await open(tester);
    for (final (key, name) in [
      ('yellow', 'Default'),
      ('blue', 'Fact'),
      ('purple', 'Meta'),
    ]) {
      final chip = find.byKey(ValueKey('colour-$key'));
      await tester.ensureVisible(chip);
      expect(
        find.descendant(of: chip, matching: find.text(name)),
        findsOneWidget,
        reason: key,
      );
      expect(find.descendant(of: chip, matching: find.text(key)), findsNothing);
    }
  });
}
