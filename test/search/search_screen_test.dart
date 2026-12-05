import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/screens/search_screen.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

/// A small library: a book with a tagged highlight and an untagged one, and a standalone quote.
Future<void> _seed(MemoryLibrary lib) async {
  final w = await lib.addWork(
    const WorkDraft(title: 'The Dispossessed', creator: 'Ursula Le Guin'),
  );
  await lib.addQuote(
    QuoteDraft(
      text: 'There is nothing so wholly anarchic as the unknown.',
      workId: w.id,
      tags: const ['garden'],
    ),
  );
  await lib.addQuote(
    QuoteDraft(text: 'The only way out is through.', workId: w.id),
  );
  await lib.addQuote(const QuoteDraft(text: 'Simplify, simplify.'));
}

Future<MemoryLibrary> _open(
  WidgetTester tester, {
  Future<void> Function(MemoryLibrary lib)? seed,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final lib = MemoryLibrary();
  await (seed ?? _seed)(lib);
  await tester.pumpWidget(
    MaterialApp(
      home: SearchScreen(store: lib, picker: _Picker()),
    ),
  );
  await tester.pumpAndSettle();
  return lib;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Finder _quote(String part) => find.textContaining(part, findRichText: true);

void main() {
  testWidgets('searches the phone, says so, and shows the sections', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Search your library'), findsOneWidget);
    expect(find.textContaining('Searching this phone'), findsOneWidget);

    await _type(tester, 'dispossessed');
    expect(find.text('Titles'), findsOneWidget);
    expect(find.text('The Dispossessed'), findsWidgets);
    expect(find.textContaining('Showing results for'), findsNothing);

    await _type(tester, 'gar');
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('#garden'), findsOneWidget);
  });

  testWidgets('every word must match, in any order', (tester) async {
    await _open(tester);
    await _type(tester, 'unknown anarc');
    expect(_quote('nothing so wholly anarchic'), findsOneWidget);
    expect(_quote('only way out'), findsNothing);

    await _type(tester, 'unknown through');
    expect(find.text('Nothing matches.'), findsOneWidget);
  });

  testWidgets('a misspelt word is corrected, and the page says so', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'anarchy');
    expect(
      find.textContaining('Showing results for', findRichText: true),
      findsOneWidget,
    );
    expect(find.widgetWithText(InkWell, 'anarchic'), findsOneWidget);
    expect(_quote('nothing so wholly anarchic'), findsOneWidget);
  });

  testWidgets('"Search instead for" keeps what was typed', (tester) async {
    await _open(tester);
    await _type(tester, 'anarchy');
    await tester.tap(find.widgetWithText(InkWell, 'anarchy'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
  });

  testWidgets('a scope chip searches again within that scope', (tester) async {
    await _open(tester);
    await _type(tester, 'simplify');
    expect(_quote('Simplify, simplify.'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Books'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
  });

  testWidgets('a filter chosen from a suggestion narrows the search', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'the');
    expect(_quote('only way out'), findsOneWidget);
    expect(_quote('nothing so wholly anarchic'), findsOneWidget);
    await _type(tester, 'gar');
    await tester.tap(find.widgetWithText(ActionChip, 'Tag: garden'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Tag: garden'), findsOneWidget);
    expect(_quote('nothing so wholly anarchic'), findsOneWidget);
    expect(_quote('only way out'), findsNothing);

    // taking the chip off searches again without it
    await tester.tap(
      find
          .descendant(
            of: find.widgetWithText(InputChip, 'Tag: garden'),
            matching: find.byType(Icon),
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Tag: garden'), findsNothing);
  });

  testWidgets('a field typed in the box is a filter too', (tester) async {
    await _open(tester);
    await _type(tester, 'the author:"Ursula Le Guin"');
    expect(_quote('only way out'), findsOneWidget);
    expect(_quote('Simplify'), findsNothing);
  });

  testWidgets('a genre typed in the box is a filter', (tester) async {
    await _open(
      tester,
      seed: (lib) async {
        final a = await lib.addWork(const WorkDraft(title: 'Dune'));
        await lib.setWorkDetails(
          a.id,
          const WorkDetails(genres: ['Science fiction']),
        );
        await lib.addWork(const WorkDraft(title: 'Walden'));
      },
    );
    await _type(tester, 'genre:"Science fiction"');
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Walden'), findsNothing);
  });

  testWidgets('the words are marked in a quote', (tester) async {
    await _open(tester);
    await _type(tester, 'simplify');
    final rich = tester.widgetList<RichText>(find.byType(RichText)).where((r) {
      return r.text.toPlainText() == 'Simplify, simplify.';
    });
    expect(rich, isNotEmpty);
  });

  testWidgets('nothing found says so', (tester) async {
    await _open(tester);
    await _type(tester, 'zzzz');
    expect(find.text('Nothing matches.'), findsOneWidget);
  });

  testWidgets('a quote hit opens the quote', (tester) async {
    await _open(tester);
    await _type(tester, 'anarchic');
    await tester.tap(_quote('nothing so wholly anarchic'));
    await tester.pumpAndSettle();
    expect(find.byType(QuoteScreen), findsOneWidget);
  });
}
