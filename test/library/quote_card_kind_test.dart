import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/kind_fields.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/filtered_quotes_screen.dart';
import 'package:tippani/screens/library_widgets.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

/// A quote of its own, as a card in a list: it says what kind of thing it is.
void main() {
  Future<void> list(WidgetTester tester, QuoteDraft draft) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    await lib.addQuote(draft);
    await tester.pumpWidget(
      MaterialApp(
        home: FilteredQuotesScreen(
          store: lib,
          picker: NoPicker(),
          title: 'kept',
          tag: 'kept',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a proverb with no one named is headed Proverb, not Note', (
    tester,
  ) async {
    await list(
      tester,
      const QuoteDraft(
        text: 'Still waters run deep.',
        tags: ['kept'],
        kindFields: KindFields(kind: 'proverb'),
      ),
    );
    expect(find.text('Proverb'), findsOneWidget);
    expect(find.text('Note'), findsNothing);
  });

  testWidgets('a letter with someone named says it is a letter beside them', (
    tester,
  ) async {
    await list(
      tester,
      const QuoteDraft(
        text: 'Dear Theo',
        speaker: 'Vincent',
        tags: ['kept'],
        kindFields: KindFields(kind: 'letter'),
      ),
    );
    expect(find.textContaining('Letter'), findsOneWidget);
  });

  testWidgets('a work tile with no one and no year has no empty line', (
    tester,
  ) async {
    Future<double> gap(String creator) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkTile(
              work: Work(
                id: 1,
                kind: WorkKind.book,
                title: 'Walden',
                creator: creator,
                year: null,
                language: '',
                createdAt: DateTime(2020),
                updatedAt: DateTime(2020),
              ),
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getTopLeft(find.text('BOOK')).dy -
          tester.getBottomLeft(find.text('Walden')).dy;
    }

    final withCreator = await gap('Thoreau');
    final without = await gap('');
    expect(without, lessThan(withCreator - 10));
  });
}
