// The bar in a quote's colour runs beside its words, as tall as they are: one line or five.
//
// The bar is found by its colour, the quote's own (`quoteColour`), since it carries no words to find it by.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart' show SystemBackupPicker;
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/quote_menu.dart';
import 'package:tippani/screens/quote_form_screen.dart' show quoteColour;

import '../support/memory_library.dart';

Quote _quote(int id, String text) => Quote(
  id: id,
  workId: 1,
  text: text,
  translation: '',
  language: '',
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: 'blue',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
);

final _work = Work(
  id: 1,
  kind: WorkKind.book,
  title: 'Walden',
  creator: 'Thoreau',
  year: 1854,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  for (final (what, words) in [
    ('one line', 'Simplify.'),
    (
      'several lines',
      'I went to the woods because I wished to live deliberately, to front '
          'only the essential facts of life, and see if I could not learn what '
          'it had to teach, and not, when I came to die, discover that I had '
          'not lived.',
    ),
  ]) {
    testWidgets('the colour bar is as tall as the words: $what', (
      tester,
    ) async {
      final q = _quote(1, words);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                QuoteTile(
                  quote: q,
                  work: _work,
                  onTap: () {},
                  onFavourite: () {},
                  menu: QuoteMenu(
                    store: MemoryLibrary(),
                    quote: q,
                    picker: const SystemBackupPicker(),
                    onChanged: () {},
                    work: _work,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.getRect(find.text(words));
      final colour = quoteColour('blue');
      final bar = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == colour,
        ),
      );
      expect(bar.width, 5);
      expect(bar.top, text.top);
      expect(bar.bottom, text.bottom);
      expect(text.left - bar.right, 12, reason: 'the gap between them');
    });
  }
}
