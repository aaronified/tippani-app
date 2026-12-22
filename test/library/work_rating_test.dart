import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_rating.dart';

/// A server answer in the contract of the `ratings` feature (Tippani API, ADR-0954; the app's ADR-0075).
Map<String, Object?> _row({
  Object? book = 8,
  Object? audio,
  Map<String, Object?>? bookIn,
  Map<String, Object?>? audioIn,
  Object? formats = const [
    {'format': 'EPUB', 'extension': 'epub', 'source': 'grimmory'},
  ],
}) => {
  'ratings': {
    'book': {'own': book, 'inherited': bookIn},
    'audio': {'own': audio, 'inherited': audioIn},
  },
  'formats': formats,
};

void main() {
  group('reading a server answer', () {
    test('own and inherited ratings, per book and audiobook', () {
      final s = ServerShelf.read(
        _row(
          book: 7,
          audio: 9,
          bookIn: {'value': 8, 'source': 'grimmory'},
          audioIn: {'value': 6, 'source': 'audiobookshelf'},
        ),
      );
      expect(s.ratingsKnown, isTrue);
      expect(s.rating, 7);
      expect(s.audioRating, 9);
      expect(s.bookInherited, const InheritedRating(8, 'grimmory'));
      expect(s.audioInherited, const InheritedRating(6, 'audiobookshelf'));
    });

    test('a null own rating is none, and a number is kept within 0 to 10', () {
      expect(ServerShelf.read(_row(book: null)).rating, 0);
      expect(ServerShelf.read(_row(book: 14)).rating, 10);
      expect(ServerShelf.read(_row(book: -3)).rating, 0);
    });

    test(
      'an inherited rating outside 1 to 10, or not a rating, is left out',
      () {
        expect(
          ServerShelf.read(_row(bookIn: {'value': 0, 'source': 'grimmory'}))
              .bookInherited,
          isNull,
        );
        expect(
          ServerShelf.read(_row(bookIn: {'value': 11, 'source': 'grimmory'}))
              .bookInherited,
          isNull,
        );
        expect(
          ServerShelf.read(_row(bookIn: {'source': 'grimmory'})).bookInherited,
          isNull,
        );
        expect(
          ServerShelf.read(_row(bookIn: {'value': 'x'})).bookInherited,
          isNull,
        );
      },
    );

    test('a server with no ratings leaves them unknown, never zero', () {
      final s = ServerShelf.read({'title': 'Walden'});
      expect(s.ratingsKnown, isFalse);
      expect(s.formats, isNull, reason: 'null means the server did not say');
    });

    test('files: named in capitals, none is empty, rubbish is dropped', () {
      final s = ServerShelf.read(
        _row(
          formats: [
            {'format': 'epub', 'extension': 'EPUB', 'source': 'Grimmory'},
            {'format': 'AUDIOBOOK'},
            {'extension': 'pdf'},
            'junk',
          ],
        ),
      );
      expect(s.formats, [
        const FileFormat('EPUB', extension: 'epub', source: 'grimmory'),
        const FileFormat('AUDIOBOOK'),
      ]);
      expect(s.formats!.last.isAudio, isTrue);
      expect(ServerShelf.read(_row(formats: const [])).formats, isEmpty);
    });

    test('anything that is not a row reads as nothing', () {
      expect(ServerShelf.read(null).ratingsKnown, isFalse);
      expect(ServerShelf.read('x').formats, isNull);
    });
  });

  group('which rating is shown', () {
    test('the reader\'s own wins over an inherited one', () {
      final r = shownRating(7, const InheritedRating(9, 'grimmory'))!;
      expect(r.halves, 7);
      expect(r.own, isTrue);
    });

    test('an inherited one shows where there is no own, with its source', () {
      final r = shownRating(0, const InheritedRating(9, 'grimmory'))!;
      expect(r.halves, 9);
      expect(r.own, isFalse);
      expect(r.source, 'grimmory');
      expect(shownRating(0, null), isNull);
    });

    test('a scope reads the book, the audiobook, or the better of the two', () {
      const d = WorkDetails(
        rating: 6,
        audioInherited: InheritedRating(9, 'audiobookshelf'),
      );
      expect(d.halvesFor(RatingScope.book), 6);
      expect(d.halvesFor(RatingScope.audio), 9);
      expect(d.halvesFor(RatingScope.any), 9);
      expect(const WorkDetails().halvesFor(RatingScope.any), 0);
    });
  });

  group('keeping it on the phone', () {
    test('a record round-trips with both ratings, the inherited ones and the files', () {
      const d = WorkDetails(
        rating: 7,
        audioRating: 9,
        bookInherited: InheritedRating(8, 'grimmory'),
        audioInherited: InheritedRating(6, 'audiobookshelf'),
        formats: [FileFormat('EPUB', extension: 'epub', source: 'grimmory')],
      );
      final back = WorkDetails.fromJson(jsonDecode(jsonEncode(d.toJson())));
      expect(back.rating, 7);
      expect(back.audioRating, 9);
      expect(back.bookInherited, d.bookInherited);
      expect(back.audioInherited, d.audioInherited);
      expect(back.formats, d.formats);
      expect(back.ratingsFromServer, isFalse, reason: 'the mark is never kept');
    });

    test('a record kept before this release still reads, rating and all', () {
      // what 0.18 wrote: the phone's own rating, and no ratings or files
      final old = WorkDetails.fromJson({
        'description': 'A pond.',
        'rating': 7,
        'status': 'completed',
      });
      expect(old.rating, 7);
      expect(old.audioRating, 0);
      expect(old.bookInherited, isNull);
      expect(old.formats, isNull);
      expect(old.bookRating!.own, isTrue);
      // and it writes back as it was, with nothing added
      final json = old.toJson();
      expect(json.containsKey('ratings'), isFalse);
      expect(json.containsKey('formats'), isFalse);
    });

    test('files alone keep the record, empty files too', () {
      expect(const WorkDetails(formats: []).isEmpty, isFalse);
      expect(const WorkDetails(formats: []).hasNoRecord, isTrue);
      expect(const WorkDetails().isEmpty, isTrue);
    });

    test('an own rating and files do not make a work "described"', () {
      // worksLackingMetadata asks hasNoRecord: files and inherited ratings arrive with every work and must not stop
      // its description being fetched
      const d = WorkDetails(
        bookInherited: InheritedRating(8, 'grimmory'),
        formats: [FileFormat('PDF')],
      );
      expect(d.hasNoRecord, isTrue);
      expect(d.isEmpty, isFalse);
    });
  });

  group('taking the server\'s answer', () {
    test('a record from a server with ratings is marked, and its own ratings are the server\'s', () {
      final d = WorkDetails.fromServer(_row(book: 5, audio: 3));
      expect(d.ratingsFromServer, isTrue);
      final kept = const WorkDetails(rating: 9, audioRating: 9);
      final saved = d.mergedOver(kept);
      expect(saved.rating, 5);
      expect(saved.audioRating, 3);
      expect(saved.ratingsFromServer, isFalse);
    });

    test('a record from a server without ratings keeps the phone\'s own', () {
      final d = WorkDetails.fromServer({'title': 'Walden'});
      expect(d.ratingsFromServer, isFalse);
      final kept = const WorkDetails(
        rating: 9,
        audioRating: 4,
        bookInherited: InheritedRating(7, 'grimmory'),
        formats: [FileFormat('EPUB')],
      );
      final saved = d.mergedOver(kept);
      expect(saved.rating, 9);
      expect(saved.audioRating, 4);
      expect(saved.bookInherited, kept.bookInherited);
      expect(
        saved.formats,
        kept.formats,
        reason: 'no files said: keep what was',
      );
    });

    test('a change still waiting to be sent is not undone by the answer', () {
      final d = WorkDetails.fromServer(_row(book: 5), takeOwn: false);
      expect(d.ratingsFromServer, isFalse);
      final saved = d.mergedOver(const WorkDetails(rating: 9));
      expect(saved.rating, 9);
    });

    test('withShelf takes the inherited ratings and files even while an own rating waits', () {
      final s = ServerShelf.read(
        _row(
          book: 2,
          bookIn: {'value': 8, 'source': 'grimmory'},
          formats: [
            {'format': 'PDF'},
          ],
        ),
      );
      final d = const WorkDetails(rating: 9).withShelf(s, takeOwn: false);
      expect(d.rating, 9);
      expect(d.bookInherited, const InheritedRating(8, 'grimmory'));
      expect(d.formats, [const FileFormat('PDF')]);
    });

    test('a server that did not say files leaves the files alone', () {
      final s = ServerShelf.read({'ratings': _row()['ratings']});
      final d = const WorkDetails(formats: [FileFormat('EPUB')]).withShelf(s);
      expect(d.formats, [const FileFormat('EPUB')]);
    });
  });
}
