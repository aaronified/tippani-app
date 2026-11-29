// Knows: how a search box is read into words and phrases (search_terms.dart) and how a word is corrected against the
// library's words (typo_correct.dart). The server's rules are the reference: 1 edit for 3 to 5 letters, 2 for more,
// nothing under 3 letters, a live prefix is not a typo, ties go to the lowest distance, then the commoner word, then
// alphabetical order, and the word being typed may be a typo in the start of a longer word.
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/search/search_terms.dart';
import 'package:tippani/search/typo_correct.dart';

SearchVocabularyIndex _vocab(Map<String, int> df) => SearchVocabularyIndex(df);

String? _fix(Map<String, int> df, String words) {
  final out = _vocab(df).correct(searchTerms(words));
  return out == null ? null : termsText(out);
}

void main() {
  group('reading the box', () {
    test('loose words are split on spaces, commas and semicolons', () {
      expect(searchTerms('Shaw  red, Tim;x').map((t) => t.text), [
        'shaw',
        'red',
        'tim',
        'x',
      ]);
    });

    test('a quoted run is one phrase and the rest stays loose', () {
      final t = searchTerms('"To Be" hamlet');
      expect(t, [
        const SearchTerm('to be', phrase: true),
        const SearchTerm('hamlet'),
      ]);
      expect(termsText(t), '"to be" hamlet');
    });

    test('an unclosed quote is dropped and its words are loose', () {
      expect(searchTerms('"to be').map((t) => t.phrase), [false, false]);
    });

    test('an empty pair of quotes is nothing', () {
      expect(searchTerms('"" hamlet').map((t) => t.text), ['hamlet']);
    });
  });

  group('matching', () {
    test('every word in some field, not all in one', () {
      final t = searchTerms('moby melville');
      expect(allTermsIn(['Moby Dick', 'Herman Melville'], t), isTrue);
      expect(allTermsIn(['Moby Dick', 'Herman Hesse'], t), isFalse);
    });

    test('a phrase must be in one field as written', () {
      final t = searchTerms('"dick herman"');
      expect(allTermsIn(['Moby Dick', 'Herman Melville'], t), isFalse);
      expect(allTermsIn(['Moby Dick Herman'], t), isTrue);
    });

    test('the kind of match: whole word, word start, inside a word', () {
      const rest = SearchTerm('rest');
      expect(matchKind('The Rest', rest), 0);
      expect(matchKind('Restoration', rest), 1);
      expect(matchKind('Forest', rest), 2);
      expect(matchKind('Moon', rest), -1);
      expect(matchKind('Forest rest', rest), 0, reason: 'the best place wins');
    });
  });

  group('typo correction', () {
    final df = {
      'shawshank': 3,
      'redemption': 2,
      'walden': 1,
      'cat': 1,
      'car': 4,
    };

    test('a word within the budget becomes the nearest library word', () {
      expect(_fix(df, 'shawshnk'), 'shawshank');
      expect(_fix(df, 'redempton'), 'redemption');
    });

    test('a word of 3 to 5 letters gets one edit, a longer one two', () {
      expect(
        _fix({'water': 1}, 'wotar'),
        isNull,
        reason: 'two edits on 5 letters',
      );
      expect(_fix({'water': 1}, 'watr'), 'water');
      final v = {'redemption': 1, 'walden': 1};
      expect(_fix(v, 'redmptn walden'), isNull, reason: 'three edits');
      expect(_fix(v, 'redmption walden'), 'redemption walden');
    });

    test('a word under three letters is left alone', () {
      expect(_fix({'ox': 1, 'on': 5}, 'oz'), isNull);
    });

    test('a library word, the start of one, or inside one is not a typo', () {
      expect(_fix(df, 'walden'), isNull);
      expect(_fix(df, 'shaw'), isNull);
      expect(_fix(df, 'hank'), isNull);
    });

    test('a tie goes to the lowest distance, then the commoner word', () {
      // "cag" is one edit from both; car is in more documents
      expect(_fix(df, 'cag'), 'car');
      // a nearer word beats a commoner one
      expect(_fix({'tale': 1, 'tall': 9, 'tal': 9}, 'tale'), isNull);
      expect(_fix({'bark': 9, 'bank': 1, 'barn': 1}, 'banc'), 'bank');
    });

    test('equal distance and frequency go alphabetically', () {
      expect(_fix({'cab': 2, 'cat': 2}, 'cac'), 'cab');
    });

    test('the last word may be a typo in the start of a longer word', () {
      expect(_fix({'shawshank': 1}, 'shawsq'), 'shawshank');
      // the same word earlier in the query is a whole word, so it is not stretched
      expect(_fix({'shawshank': 1, 'red': 1}, 'shawsq red'), isNull);
    });

    test('a phrase is never corrected', () {
      expect(_fix(df, '"shawshnk"'), isNull);
      expect(_fix(df, '"shawshnk" walden'), isNull);
    });

    test('only the wrong word changes', () {
      expect(_fix(df, 'walden shawshnk'), 'walden shawshank');
    });
  });
}
