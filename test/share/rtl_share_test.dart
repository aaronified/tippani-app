import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/quote_text.dart';
import 'package:tippani/library/share_format.dart';
import 'package:tippani/share/share_picture.dart';

import '../support/text_ink.dart';

// An Arabic quote sent to someone reads right to left: on the picture its words, their credit and the line under it
// keep to the right, its marks face the words and its credit is joined with the Arabic comma; sent as text, the
// marks and the comma are the same.

const words = 'إنما الأمم الأخلاق ما بقيت.';
const title = 'ألف ليلة وليلة';
const author = 'مؤلف مجهول';

Quote arabicQuote({String color = 'yellow'}) => Quote(
  id: 1,
  workId: 1,
  text: words,
  translation: 'Nations are their morals.',
  language: 'ar',
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: color,
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
);

Work arabicWork() => Work(
  id: 1,
  kind: WorkKind.book,
  title: title,
  creator: author,
  year: null,
  language: 'ar',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Future<void> picture(WidgetTester t, {bool tint = false}) async {
  t.view.physicalSize = const Size(700, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SharePicture(
            quote: arabicQuote(),
            work: arabicWork(),
            on: const {'quote', 'translation', 'author', 'work'},
            tint: tint,
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets(
    'on a share picture an Arabic quote keeps to the right, its marks facing the words and its full stop on the left',
    (t) async {
      await picture(t);
      final quote = paragraphWith('بقيت');
      final text = said(t, quote);
      expect(text[0], '”');
      expect(text[text.length - 1], '“');
      expect(
        letterAt(t, quote, 0).right,
        moreOrLessEquals(lineInkAt(t, quote, 0).right, epsilon: 1),
      );
      expect(
        letterAt(t, quote, text.indexOf('.')).right,
        lessThanOrEqualTo(letterAt(t, quote, text.indexOf('بقيت')).left + 0.5),
      );
      // the right edge of the words is the right edge of the card's text, where the credit also ends
      final credit = paragraphWith(author);
      expect(
        inkOf(t, credit).right,
        moreOrLessEquals(inkOf(t, quote).right, epsilon: 2),
      );
      // the English translation under it is not turned
      expect(
        inkOf(t, paragraphWith('Nations')).left,
        lessThan(inkOf(t, quote).left + 40),
      );
    },
  );

  testWidgets(
    'the credit of an Arabic quote on a share picture is joined with the Arabic comma and opens with its dash on the right',
    (t) async {
      await picture(t);
      final credit = paragraphWith(author);
      final text = said(t, credit);
      expect(text, '— $author، $title');
      expect(
        letterAt(t, credit, 0).right,
        moreOrLessEquals(inkOf(t, credit).right, epsilon: 1),
      );
    },
  );

  testWidgets(
    'the colour bar of an Arabic quote stands at its right, where the words begin',
    (t) async {
      await picture(t, tint: true);
      final quote = inkOf(t, paragraphWith('بقيت'));
      final bar = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color ==
                shareQuoteColours['yellow'],
      );
      expect(t.getRect(bar).left, greaterThan(quote.right - 1));
    },
  );

  test('an Arabic quote sent as text has its marks facing the words and its credit joined with the Arabic comma', () {
    final sent = buildShareText(arabicQuote(), arabicWork(), const {
      'quote',
      'author',
      'work',
    }, ShareFormat.plain);
    expect(sent, '”$words“\n\n— $author، $title');
    expect(quoteShareText(arabicQuote(), null).split('\n').first, '”$words“');
  });
}
