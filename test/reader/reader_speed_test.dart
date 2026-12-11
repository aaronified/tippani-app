import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/reader/reader_controller.dart';

/// A book of pages: asking the engine for the page text answers with the page in view, and turning moves on.
class _Book implements EngineLink {
  _Book(this.pages);
  final List<String> pages;
  int at = 0;
  late ReaderController c;

  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {
    if (fn == 'next' && at < pages.length - 1) at++;
    if (fn == 'pageText') {
      c.onMessage(jsonEncode({'type': 'page-text', 'text': pages[at]}));
    }
  }
}

Future<(ReaderController, _Book)> _open(List<String> pages) async {
  SharedPreferences.setMockInitialValues({});
  final book = _Book(pages);
  final c = ReaderController(
    link: book,
    memory: ReaderMemory(await SharedPreferences.getInstance()),
    bookKey: '1/EPUB',
    pageTurnPause: Duration.zero,
  );
  book.c = c;
  c.onMessage(jsonEncode({'type': 'ready', 'title': 'H', 'language': 'en'}));
  return (c, book);
}

/// Speed reading shows one word at a time, turns the page itself, and stops when told or at the last page.
void main() {
  test(
    'every word of every page is shown in turn, and it stops at the last page',
    () async {
      final (c, book) = await _open(['one two', 'three', 'four five']);
      final seen = <String>[];
      c.addListener(() {
        if (c.speedWord.isNotEmpty &&
            (seen.isEmpty || seen.last != c.speedWord)) {
          seen.add(c.speedWord);
        }
      });
      await c.speedRead(wpm: 900);
      expect(seen, ['one', 'two', 'three', 'four', 'five']);
      expect(book.at, 2);
      expect(c.speedReading, isFalse);
      expect(c.speedWord, isEmpty);
    },
  );

  test('pressing it again stops it part way', () async {
    final (c, _) = await _open(['a b c d e f g h i j', 'k l']);
    final seen = <String>[];
    c.addListener(() {
      if (c.speedWord.isNotEmpty &&
          (seen.isEmpty || seen.last != c.speedWord)) {
        seen.add(c.speedWord);
      }
    });
    final run = c.speedRead(wpm: 900);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(c.speedReading, isTrue);
    await c.speedRead();
    await run;
    expect(c.speedReading, isFalse);
    expect(seen.length, lessThan(12));
    expect(seen, isNotEmpty);
  });
}
