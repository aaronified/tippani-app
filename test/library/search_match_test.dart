// Knows: the pure functions that decide what a search result shows, `search_match.dart`. They are the observable
// unit here: what screen text they produce is covered in library_screens_test.dart; this pins the edges (where a
// snippet is cut, which field wins, what counts as already visible) that a screen test would need many rows for.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/search_match.dart';

Work work(String title, String creator, {WorkDetails? d}) => Work(
  id: 1,
  kind: WorkKind.book,
  title: title,
  creator: creator,
  year: 2000,
  language: 'en',
  createdAt: DateTime(2020),
  updatedAt: DateTime(2020),
  details: d ?? const WorkDetails(),
);

Quote quote({
  String text = 'Plain words.',
  String translation = '',
  String note = '',
  String speaker = '',
  List<String> tags = const [],
}) => Quote(
  id: 1,
  workId: null,
  text: text,
  translation: translation,
  language: 'en',
  speaker: speaker,
  chapter: '',
  location: '',
  note: note,
  color: 'yellow',
  favorite: false,
  notedAt: DateTime(2020),
  source: 'manual',
  createdAt: DateTime(2020),
  updatedAt: DateTime(2020),
  tags: tags,
);

void main() {
  group('snippetAround', () {
    test('a short text comes back whole', () {
      expect(snippetAround('Trojan Cycle', 'tro'), 'Trojan Cycle');
    });

    test('a long text is cut around the match with … where it was cut', () {
      final text =
          'One two three four five six seven eight nine ten eleven twelve '
          'thirteen fourteen Patrick Trowbridge fifteen sixteen seventeen '
          'eighteen nineteen twenty';
      final s = snippetAround(text, 'tro');
      expect(s, contains('Trowbridge'));
      expect(s.startsWith('…'), isTrue);
      expect(s.endsWith('…'), isTrue);
      expect(s.length, lessThan(text.length));
    });

    test('a match at the very start is not cut on the left', () {
      final s = snippetAround('Trowbridge ${'x' * 200}', 'tro');
      expect(s.startsWith('…'), isFalse);
      expect(s, startsWith('Trowbridge'));
    });
  });

  group('highlighted', () {
    const mark = TextStyle(fontWeight: FontWeight.bold);

    String marked(String text, String q) => [
      for (final s in highlighted(text, q, null, mark))
        if (s is TextSpan && s.style?.fontWeight == FontWeight.bold) s.text,
    ].join('|');

    test('marks every occurrence, ignoring case', () {
      expect(marked('Introduction to TROY', 'tro'), 'tro|TRO');
    });

    test('marks nothing for an empty query or no match', () {
      expect(marked('Troy', ''), '');
      expect(marked('Troy', 'zzz'), '');
    });
  });

  group('works', () {
    test(
      'a match in the title or the first name of the credit is shown already',
      () {
        expect(hiddenWorkMatch(work('Troy', 'Stephen Fry'), 'tro'), isNull);
        expect(
          hiddenWorkMatch(
            work('Cold War', 'Patrick Trowbridge, Ann Lee'),
            'tro',
          ),
          isNull,
        );
      },
    );

    test('a match in a later name of the credit is named', () {
      final hit = hiddenWorkMatch(
        work('Cold War', 'Ann Lee, Patrick Trowbridge'),
        'tro',
      );
      expect(hit, const MatchLine(MatchField.author, 'Patrick Trowbridge'));
    });

    test(
      'a match in a field the tile does not draw names that field alone',
      () {
        final w = work(
          'Sapiens',
          'Yuval Noah Harari',
          d: const WorkDetails(
            series: 'Trojan Cycle',
            genres: ['history'],
            publisher: 'Harper',
          ),
        );
        expect(
          hiddenWorkMatch(w, 'trojan'),
          const MatchLine(MatchField.series, 'Trojan Cycle'),
        );
        expect(
          hiddenWorkMatch(w, 'hist'),
          const MatchLine(MatchField.genre, 'history'),
        );
        expect(hiddenWorkMatch(w, 'zzz'), isNull);
      },
    );

    test('the title wins over every other field', () {
      final w = work(
        'Troy',
        'Stephen Fry',
        d: const WorkDetails(series: 'Trojan Cycle'),
      );
      expect(hiddenWorkMatch(w, 'tro'), isNull);
    });
  });

  group('quotes', () {
    test('a match in the first part of the words is shown already', () {
      expect(
        hiddenQuoteMatch(quote(text: 'Trojans fell.'), null, 'tro'),
        isNull,
      );
    });

    test('a match deep in a long quote is named, with its place', () {
      final q = quote(text: '${'word ' * 60}trowel ${'more ' * 20}');
      final hit = hiddenQuoteMatch(q, null, 'trowel');
      expect(hit?.field, MatchField.quote);
      expect(hit?.snippet, contains('trowel'));
    });

    test('the note, translation, speaker and tag are named', () {
      expect(
        hiddenQuoteMatch(
          quote(note: 'a troublesome claim'),
          null,
          'tro',
        )?.field,
        MatchField.note,
      );
      expect(
        hiddenQuoteMatch(quote(translation: 'Troja'), null, 'tro')?.field,
        MatchField.translation,
      );
      expect(
        hiddenQuoteMatch(quote(speaker: 'Troilus'), null, 'tro')?.field,
        MatchField.speaker,
      );
      expect(
        hiddenQuoteMatch(quote(tags: ['introspection']), null, 'tro'),
        const MatchLine(MatchField.tag, '#introspection'),
      );
    });

    test('a match in the work\'s title is shown by the card header', () {
      expect(
        hiddenQuoteMatch(quote(), work('Troy', 'Stephen Fry'), 'tro'),
        isNull,
      );
    });
  });

  group('several words', () {
    test('a work needs every word, each in any of its fields', () {
      final w = work(
        'Dune',
        'Frank Herbert',
        d: const WorkDetails(
          series: 'Dune Chronicles',
          genres: ['Science fiction'],
        ),
      );
      expect(workMatches(w, 'herb dune'), isTrue);
      expect(workMatches(w, 'science chronicles'), isTrue);
      expect(workMatches(w, 'dune walden'), isFalse);
      expect(workMatches(w, '"frank herbert"'), isTrue);
      expect(workMatches(w, '"herbert frank"'), isFalse);
    });

    test('every word is marked, wherever it is', () {
      final spans = highlighted(
        'Moby Dick by Melville',
        'dick moby',
        null,
        const TextStyle(fontWeight: FontWeight.bold),
      );
      final marked = [
        for (final s in spans.cast<TextSpan>())
          if (s.style?.fontWeight == FontWeight.bold) s.text,
      ];
      expect(marked, ['Moby', 'Dick']);
    });

    test('the series is named when it is where a word was found', () {
      final w = work(
        'Arrakis',
        'X',
        d: const WorkDetails(series: 'Dune Chronicles'),
      );
      expect(hiddenWorkMatch(w, 'arrakis'), isNull, reason: 'the title shows');
      expect(hiddenWorkMatch(w, 'chron')?.field, MatchField.series);
    });
  });
}
