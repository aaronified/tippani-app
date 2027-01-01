import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart';

import '../support/memory_library.dart';

Work work(WorkKind kind) => Work(
  id: 1,
  kind: kind,
  title: 'Sapiens',
  creator: 'Harari',
  year: 2015,
  language: 'en',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  Future<void> show(WidgetTester t, WorkKind kind, WorkForms forms) async {
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(
            body: WorkFormsRow(work: work(kind), forms: forms),
          ),
        ),
      ),
    );
  }

  group('the chips under a work', () {
    testWidgets(
      'a book with an audiobook and quotes says both, with the number',
      (t) async {
        await show(t, WorkKind.book, const WorkForms(quotes: 12, audio: true));
        expect(find.text('Audiobook'), findsOneWidget);
        expect(find.text('12 quotes'), findsOneWidget);
        expect(find.text('Book file'), findsNothing);
      },
    );

    testWidgets('a book with a file and no quotes says so', (t) async {
      await show(t, WorkKind.book, const WorkForms(file: true));
      expect(find.text('Book file'), findsOneWidget);
      expect(find.text('No quotes yet'), findsOneWidget);
    });

    testWidgets(
      'a film with its video on Jellyfin says so and counts its quotes',
      (t) async {
        await show(t, WorkKind.film, const WorkForms(quotes: 3, video: true));
        expect(find.text('Video on Jellyfin'), findsOneWidget);
        expect(find.text('3 quotes'), findsOneWidget);
        expect(find.textContaining('Quotes only'), findsNothing);
      },
    );

    testWidgets('a film with no video is quotes only, with the number', (
      t,
    ) async {
      await show(t, WorkKind.film, const WorkForms(quotes: 7));
      expect(find.text('Quotes only · 7'), findsOneWidget);
      expect(find.text('Video on Jellyfin'), findsNothing);
    });

    testWidgets('a show with nothing at all is quotes only', (t) async {
      await show(t, WorkKind.show, const WorkForms());
      expect(find.text('Quotes only'), findsOneWidget);
    });

    testWidgets('at 150% text in a narrow card a chip wraps its words and '
        'stays inside the card', (t) async {
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 140,
                    child: WorkFormsRow(
                      work: work(WorkKind.film),
                      forms: const WorkForms(quotes: 3, video: true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // nothing ran past the card's edge, and the chip is all there
      expect(t.takeException(), isNull);
      expect(find.text('Video on Jellyfin'), findsOneWidget);
      expect(
        t.getRect(find.text('Video on Jellyfin')).right,
        lessThanOrEqualTo(140),
      );
    });
  });

  test(
    'the store counts quotes by work and leaves out standalone ones',
    () async {
      final lib = MemoryLibrary();
      final a = await lib.addWork(const WorkDraft(title: 'A'));
      final b = await lib.addWork(const WorkDraft(title: 'B'));
      await lib.addQuote(QuoteDraft(text: 'one', workId: a.id));
      await lib.addQuote(QuoteDraft(text: 'two', workId: a.id));
      await lib.addQuote(const QuoteDraft(text: 'loose'));
      final counts = await lib.quoteCounts();
      expect(counts[a.id], 2);
      expect(counts.containsKey(b.id), isFalse);
      expect(counts.length, 1);
    },
  );
}
