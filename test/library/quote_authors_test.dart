import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_chips_row.dart' show PersonChip;
import 'package:tippani/screens/quote_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    String creator, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final w = await lib.addWork(WorkDraft(title: 'Notes', creator: creator));
    final q = await lib.addQuote(QuoteDraft(text: 'Simplify.', workId: w.id));
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(412, 2400),
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          home: QuoteScreen(store: lib, quoteId: q.id, picker: NoPicker()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a quote from a work by two people shows a chip for each, as '
      'the work\'s page does', (tester) async {
    await open(tester, 'Ada Lovelace, Charles Babbage');
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Charles Babbage'), findsOneWidget);
  });

  testWidgets('a name that fits its chip at normal size still fits at large '
      'text', (tester) async {
    const name = 'Ibn al-Haytham';
    await open(tester, name, textScale: 1.5);
    final p = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.byType(PersonChip), matching: find.text(name)),
    );
    expect(p.didExceedMaxLines, isFalse);
  });

  testWidgets('a long name is printed whole on the quote\'s own page, at '
      'large text too', (tester) async {
    const name =
        'Maria-Ximena Esperanza Guadalupe de los Ángeles Fernández-Villaseñor';
    for (final scale in [1.0, 1.5]) {
      await open(tester, name, textScale: scale);
      // the author's chip, and the From card under it: neither cut short
      final shown = tester.allRenderObjects
          .whereType<RenderParagraph>()
          .where((p) => p.text.toPlainText() == name)
          .toSet();
      expect(shown, hasLength(2));
      expect(
        shown.any((p) => p.didExceedMaxLines),
        isFalse,
        reason: 'not cut short at ${scale}x',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'the pencil stands beside six authors, not on a line of its own',
    (tester) async {
      const six = [
        'Ada Lovelace',
        'Charles Babbage',
        'Grace Hopper',
        'Alan Turing',
        'Katherine Johnson',
        'Edsger Dijkstra',
      ];
      for (final scale in [1.0, 1.5]) {
        await open(tester, six.join(', '), textScale: scale);
        final chips = [
          for (final name in six)
            tester.getRect(find.widgetWithText(PersonChip, name)),
        ];
        final top = chips.map((c) => c.top).reduce((a, b) => a < b ? a : b);
        final bottom = chips
            .map((c) => c.bottom)
            .reduce((a, b) => a > b ? a : b);
        final pencil = tester.getRect(
          find.byTooltip(
            'The author comes from the work. Change it on the work.',
          ),
        );
        expect(pencil.center.dy, inInclusiveRange(top, bottom));
        for (final c in chips) {
          expect(pencil.left, greaterThanOrEqualTo(c.right - 0.5));
        }
      }
    },
  );
}
