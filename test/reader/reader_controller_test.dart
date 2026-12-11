import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_style.dart';

import '../support/memory_library.dart';

class _Link implements EngineLink {
  final calls = <String>[];
  final args = <List<Object?>>[];

  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {
    calls.add(fn);
    args.add(a);
  }
}

String _msg(Map<String, Object?> m) => jsonEncode(m);

Future<(ReaderController, _Link, MemoryLibrary, int)> _reader() async {
  SharedPreferences.setMockInitialValues({});
  final lib = MemoryLibrary();
  final w = await lib.addWork(const WorkDraft(title: 'Harbour Lamps'));
  final link = _Link();
  final c = ReaderController(
    link: link,
    memory: ReaderMemory(await SharedPreferences.getInstance()),
    bookKey: '${w.id}/EPUB',
    store: lib,
    workId: w.id,
  );
  return (c, link, lib, w.id);
}

void main() {
  test(
    'a passage the reader marks is kept as a quote of the work, at its place',
    () async {
      final (c, link, lib, id) = await _reader();
      c.onMessage(_msg({'type': 'ready', 'title': 'Harbour Lamps', 'toc': []}));
      c.onMessage(
        _msg({
          'type': 'selection',
          'text': 'The lamps were lit at dusk.',
          'cfi': 'epubcfi(/6/4!/4/2,/1:0,/1:27)',
          'rect': {'left': 1, 'top': 2, 'right': 3, 'bottom': 4},
        }),
      );
      expect(c.selection, isNotNull);
      await c.highlight(colour: 'green', note: 'dusk');

      final quotes = await lib.quotes(workId: id);
      expect(quotes, hasLength(1));
      expect(quotes.single.text, 'The lamps were lit at dusk.');
      expect(quotes.single.location, startsWith('epubcfi('));
      expect(quotes.single.color, 'green');
      expect(quotes.single.note, 'dusk');
      expect(c.selection, isNull);
      expect(link.calls, contains('addAnnotation'));
    },
  );

  test('marks already made are drawn when the book opens, and removing one deletes the quote', () async {
    final (c, link, lib, id) = await _reader();
    await lib.addQuote(
      QuoteDraft(
        text: 'a',
        workId: id,
        location: 'epubcfi(/6/2)',
        color: 'pink',
      ),
    );
    await lib.addQuote(QuoteDraft(text: 'typed by hand', workId: id));
    c.onMessage(_msg({'type': 'ready', 'toc': []}));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(
      c.marks,
      hasLength(1),
      reason: 'only a quote with a place in the book is a mark',
    );
    expect(link.calls, contains('setAnnotations'));

    await c.removeMark(c.marks.single);
    expect(await lib.quotes(workId: id), hasLength(1));
    expect(c.marks, isEmpty);
  });

  test('a book reopens where it was left', () async {
    final (c, link, _, _) = await _reader();
    c.onMessage(
      _msg({'type': 'relocate', 'fraction': 0.4, 'cfi': 'epubcfi(/6/8)'}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 700));
    await c.open(url: 'http://x/book.epub', name: 'book.epub');
    final sent = link.args.last.single as Map;
    expect(sent['lastCFI'], 'epubcfi(/6/8)');
  });

  test(
    'the tap zones turn the page and the middle shows or hides the bars',
    () async {
      final (c, link, _, _) = await _reader();
      c.onMessage(_msg({'type': 'tap', 'zone': 'right'}));
      c.onMessage(_msg({'type': 'tap', 'zone': 'left'}));
      expect(link.calls, ['goRight', 'goLeft']);
      final before = c.chrome;
      c.onMessage(_msg({'type': 'tap', 'zone': 'center'}));
      expect(c.chrome, !before);
    },
  );

  test('a message that is not JSON is ignored', () async {
    final (c, _, _, _) = await _reader();
    c.onMessage('not json');
    c.onMessage('[1,2]');
    expect(c.phase, ReaderPhase.loading);
  });

  test('how a page is set survives a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final m = ReaderMemory(await SharedPreferences.getInstance());
    await m.saveStyle(const ReaderStyle(theme: 'sepia', fontSize: 24));
    final back = ReaderMemory(await SharedPreferences.getInstance()).style();
    expect(back.theme, 'sepia');
    expect(back.fontSize, 24);
    expect(ReaderStyle.decode('garbage').theme, 'paper');
  });

  test('a quote saved elsewhere is listed, searched for by its words, and drawn once found', () async {
    final (c, link, lib, id) = await _reader();
    await lib.addQuote(
      QuoteDraft(
        text: 'The lamps were lit at dusk, one by one.',
        workId: id,
        chapter: 'One: Harbour',
        color: 'blue',
      ),
    );
    await lib.addQuote(
      QuoteDraft(text: 'Never in this edition at all.', workId: id),
    );
    c.onMessage(_msg({'type': 'ready', 'title': 'Harbour Lamps', 'toc': []}));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // both are listed, neither has a place yet, and the engine is asked where they are
    expect(c.notes, hasLength(2));
    expect(c.notes.every((n) => n.cfi == null), isTrue);
    expect(c.marks, isEmpty);
    final i = link.calls.indexOf('locate');
    expect(i, isNonNegative);
    final asked = (link.args[i].single! as List).cast<Map>();
    expect(asked.map((a) => a['text']), contains(startsWith('The lamps')));

    final first = c.notes.firstWhere((n) => n.text.startsWith('The lamps'));
    c.onMessage(
      _msg({
        'type': 'located',
        'key': '${first.quoteId}',
        'cfi': 'epubcfi(/6/4!/4/2/1:0)',
      }),
    );
    final other = c.notes.firstWhere((n) => n.text.startsWith('Never'));
    c.onMessage(
      _msg({'type': 'located', 'key': '${other.quoteId}', 'cfi': null}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(
      c.notes.firstWhere((n) => n.quoteId == first.quoteId).cfi,
      'epubcfi(/6/4!/4/2/1:0)',
    );
    expect(c.marks.map((m) => m.quoteId), [first.quoteId]);
    expect(c.marks.single.colour, 'blue');
    expect(link.calls.where((f) => f == 'setAnnotations').length, 2);
    // the quote itself is untouched: nothing was written back to the library
    final stored = await lib.quotes(workId: id);
    expect(stored.every((q) => q.location.isEmpty), isTrue);
  });
}
