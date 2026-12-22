import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_card.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/screens/work_read_screen.dart';
import 'package:tippani/text/text_direction.dart';

import '../support/memory_library.dart';
import '../support/text_ink.dart';

// A quote in Arabic reads right to left wherever it is printed: against the right edge, its opening mark on the right
// and its closing mark and full stop on the left. The app around it does not turn.

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;

  @override
  Future<PickedFile?> pick() async => null;
}

const arabic = 'إنما الأمم الأخلاق ما بقيت.';
const lastWord = 'بقيت';

Quote quoteOf(String text, {String language = '', int? workId}) => Quote(
  id: 1,
  workId: workId,
  text: text,
  translation: '',
  language: language,
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: 'yellow',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
);

Future<void> phone(WidgetTester t) async {
  t.view.physicalSize = const Size(412, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// What a reader sees of a quote printed between marks: which mark is at each end, where the full stop is, and
/// which side of the page the words keep to.
void expectReadsRightToLeft(WidgetTester t, Finder words, {Rect? within}) {
  final text = said(t, words);
  final ink = inkOf(t, words);
  final first = letterAt(t, words, 0);
  final last = letterAt(t, words, text.length - 1);
  // the mark that opens the quote is at its right end, curled towards the words; the one that closes it at the left
  expect(
    first.right,
    moreOrLessEquals(lineInkAt(t, words, 0).right, epsilon: 1),
  );
  expect(
    last.left,
    moreOrLessEquals(lineInkAt(t, words, text.length - 1).left, epsilon: 1),
  );
  expect(text[0], '”');
  expect(text[text.length - 1], '“');
  // the full stop follows the last word, to its left
  final stop = text.lastIndexOf('.');
  final word = text.lastIndexOf(lastWord);
  expect(
    letterAt(t, words, stop).right,
    lessThanOrEqualTo(letterAt(t, words, word).left + 0.5),
  );
  // and the words keep to the right of the column they are in
  final column = within ?? Offset.zero & t.view.physicalSize;
  expect(ink.center.dx, greaterThan(column.center.dx));
}

void main() {
  group('which way a piece of text reads', () {
    test('a quote\'s language decides, whatever its first letter', () {
      expect(textDirectionOf('Nations', language: 'ar'), TextDirection.rtl);
      expect(textDirectionOf('', language: 'Hebrew'), TextDirection.rtl);
      expect(textDirectionOf('', language: 'fa-IR'), TextDirection.rtl);
      expect(textDirectionOf(arabic, language: 'bn'), TextDirection.ltr);
      expect(textDirectionOf('', language: 'heb'), TextDirection.rtl);
      expect(textDirectionOf(arabic, language: 'und'), TextDirection.rtl);
    });

    test(
      'without a language the first letter decides, past marks and numbers',
      () {
        expect(textDirectionOf(arabic), TextDirection.rtl);
        expect(textDirectionOf('“12 שלום עולם'), TextDirection.rtl);
        expect(textDirectionOf('٣ $arabic'), TextDirection.rtl);
        expect(textDirectionOf('Simplify, simplify.'), TextDirection.ltr);
        expect(textDirectionOf('পথের পাঁচালী'), TextDirection.ltr);
        expect(
          textDirectionOf(arabic, language: 'Klingon pidgin'),
          TextDirection.rtl,
        );
        expect(textDirectionOf('1984 — ?'), isNull);
      },
    );

    test(
      'marks face the words, and an apostrophe inside them is left alone',
      () {
        expect(inQuoteMarks('it’s', TextDirection.ltr), '“it’s”');
        expect(inQuoteMarks('שלום’', TextDirection.rtl), '”שלום’“');
        expect(
          inQuoteMarks('x', TextDirection.rtl, wrapped: '«x»'),
          '«x»',
          reason: 'guillemets are turned by the bidi algorithm itself',
        );
      },
    );

    test('Arabic names are joined with the Arabic comma, every other script with the Latin one', () {
      expect(listComma(['ألف ليلة وليلة', 'مؤلف مجهول']), '، ');
      expect(listComma(['שלום', 'עולם']), ', ');
      expect(listComma(['Walden', 'Thoreau']), ', ');
    });
  });

  testWidgets(
    'an Arabic quote on its page reads right to left, marks and full stop at its own ends',
    (t) async {
      await phone(t);
      final lib = MemoryLibrary();
      final q = await lib.addQuote(
        const QuoteDraft(text: arabic, language: 'ar'),
      );
      await t.pumpWidget(
        MaterialApp(
          home: QuoteScreen(store: lib, quoteId: q.id, picker: _NoPicker()),
        ),
      );
      await t.pumpAndSettle();
      expectReadsRightToLeft(t, paragraphWith(lastWord));
      // the page around it stays the app's own way round: its labels still start on the left
      expect(t.getRect(find.text('YOUR NOTE')).left, lessThan(100));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('an Arabic note on a quote\'s page keeps to the right', (
    t,
  ) async {
    await phone(t);
    final lib = MemoryLibrary();
    final q = await lib.addQuote(
      const QuoteDraft(text: 'Simplify.', note: 'ملاحظتي'),
    );
    await t.pumpWidget(
      MaterialApp(
        home: QuoteScreen(store: lib, quoteId: q.id, picker: _NoPicker()),
      ),
    );
    await t.pumpAndSettle();
    expect(inkOf(t, paragraphWith('ملاحظتي')).right, greaterThan(300));
    expect(inkOf(t, paragraphWith('Simplify')).left, lessThan(100));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'reading a work straight through, an Arabic quote reads right to left',
    (t) async {
      await phone(t);
      final work = Work(
        id: 1,
        kind: WorkKind.book,
        title: 'ألف ليلة وليلة',
        creator: '',
        year: null,
        language: 'ar',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      await t.pumpWidget(
        MaterialApp(
          home: WorkReadScreen(
            work: work,
            quotes: [quoteOf(arabic, workId: 1)],
          ),
        ),
      );
      await t.pumpAndSettle();
      expectReadsRightToLeft(t, paragraphWith(lastWord));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a passage in an anthology, in Arabic, reads right to left', (
    t,
  ) async {
    await phone(t);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuoteCard(
            quote: quoteOf(arabic),
            work: null,
            show: const {'quote'},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expectReadsRightToLeft(t, paragraphWith(lastWord));
  });

  testWidgets(
    'a passage in an anthology, in English, still reads left to right',
    (t) async {
      await phone(t);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuoteCard(
              quote: quoteOf('Simplify, simplify.'),
              work: null,
              show: const {'quote'},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final words = paragraphWith('Simplify');
      expect(said(t, words), '“Simplify, simplify.”');
      expect(inkOf(t, words).center.dx, lessThan(206));
    },
  );

  testWidgets('editing an Arabic quote, its words box writes from the right', (
    t,
  ) async {
    await phone(t);
    final lib = MemoryLibrary();
    const short = 'ما بقيت.';
    final q = await lib.addQuote(const QuoteDraft(text: short, language: 'ar'));
    await t.pumpWidget(
      MaterialApp(
        home: QuoteFormScreen(store: lib, quote: q),
      ),
    );
    await t.pumpAndSettle();
    final box = find.widgetWithText(TextField, 'The words');
    // the words start at the right edge of the box and end, full stop and all, to the left of where they began
    expect(caretIn(t, box, 0).dx, greaterThan(boxOf(t, box).center.dx));
    expect(
      caretIn(t, box, short.length).dx,
      lessThan(caretIn(t, box, 0).dx - 50),
    );
    // the translation, in English, is not turned with it
    final translation = find.widgetWithText(TextField, 'Translation');
    await t.enterText(translation, 'Nations are their morals.');
    await t.pump();
    expect(
      caretIn(t, translation, 0).dx,
      lessThan(boxOf(t, translation).center.dx),
    );
  });

  testWidgets(
    'typing Hebrew into an empty words box turns it as the first letter arrives',
    (t) async {
      await phone(t);
      final lib = MemoryLibrary();
      await t.pumpWidget(MaterialApp(home: QuoteFormScreen(store: lib)));
      await t.pumpAndSettle();
      final box = find.widgetWithText(TextField, 'The words');
      await t.enterText(box, 'שלום עולם');
      await t.pump();
      expect(caretIn(t, box, 0).dx, greaterThan(boxOf(t, box).center.dx));
    },
  );
}
