import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/library/work_rating.dart';
import 'package:tippani/screens/work_filter_ui.dart' show offeredForms;

int _n = 1000;

Work _w(
  String title, {
  List<FileFormat>? formats,
  int rating = 0,
  int audioRating = 0,
  InheritedRating? bookIn,
  InheritedRating? audioIn,
}) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: '',
  year: 1900,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(
    formats: formats,
    rating: rating,
    audioRating: audioRating,
    bookInherited: bookIn,
    audioInherited: audioIn,
  ),
);

List<String> _t(Iterable<Work> ws) => [for (final w in ws) w.title];

void main() {
  const epub = FileFormat('EPUB', extension: 'epub', source: 'grimmory');
  const pdf = FileFormat('PDF', extension: 'pdf', source: 'grimmory');
  const cbx = FileFormat('CBX', extension: 'cbz', source: 'grimmory');
  const audiobook = FileFormat('AUDIOBOOK', source: 'grimmory');

  group('the forms a work has', () {
    test('the server\'s file types give the book\'s types and the audio', () {
      final w = _w('A', formats: const [epub, audiobook]);
      expect(WorkFormSets.none.formsOf(w), {WorkForm.audio, WorkForm.epub});
      expect(WorkFormSets.none.hasAudio(w), isTrue);
    });

    test('a server that names no files is the wording from before', () {
      final w = _w('B');
      final sets = WorkFormSets(file: {w.id});
      expect(sets.formsOf(w), {WorkForm.file});
      expect(WorkFormSets.none.formsOf(w), {WorkForm.notesOnly});
    });

    test(
      'a named type stands for the file, so a book is not also "Book file"',
      () {
        final w = _w('C', formats: const [pdf]);
        final sets = WorkFormSets(file: {w.id});
        expect(sets.formsOf(w), {WorkForm.pdf});
      },
    );

    test('the server saying there are no files makes notes only', () {
      final w = _w('D', formats: const []);
      expect(WorkFormSets.none.formsOf(w), {WorkForm.notesOnly});
    });

    test(
      'a file on the phone with the server saying none still counts as a file',
      () {
        final w = _w('E', formats: const []);
        expect(WorkFormSets(file: {w.id}).formsOf(w), {WorkForm.file});
      },
    );

    test('an audiobook on a source and a file type together', () {
      final w = _w('F', formats: const [cbx]);
      expect(WorkFormSets(audio: {w.id}).formsOf(w), {
        WorkForm.audio,
        WorkForm.cbx,
      });
    });

    test(
      'type names map: CBZ and CBR are CBX, an unknown one is a book file',
      () {
        expect(formOfFormat('cbz'), WorkForm.cbx);
        expect(formOfFormat('CBR'), WorkForm.cbx);
        expect(formOfFormat('AZW'), WorkForm.azw3);
        expect(formOfFormat('DJVU'), WorkForm.file);
        expect(formOfFormat('AUDIOBOOK'), WorkForm.audio);
      },
    );

    test('the filter keeps works by the type chosen', () {
      final a = _w('A', formats: const [epub]);
      final b = _w('B', formats: const [pdf]);
      final c = _w('C', formats: const [epub, audiobook]);
      final d = _w('D', formats: const []);
      const f = WorkFilters(forms: {WorkForm.epub});
      expect(_t(f.apply([a, b, c, d], WorkFormSets.none)), ['A', 'C']);
      const g = WorkFilters(forms: {WorkForm.epub, WorkForm.pdf});
      expect(_t(g.apply([a, b, c, d], WorkFormSets.none)), ['A', 'B', 'C']);
      const n = WorkFilters(forms: {WorkForm.notesOnly});
      expect(_t(n.apply([a, b, c, d], WorkFormSets.none)), ['D']);
    });
  });

  group('the types the filter offers', () {
    test('audio, each type the library has, notes only', () {
      final ws = [
        _w('A', formats: const [epub]),
        _w('B', formats: const [pdf, audiobook]),
      ];
      final t = WorkFilters.none.tally(ws, WorkFormSets.none);
      expect(t.formsPresent, {WorkForm.epub, WorkForm.pdf, WorkForm.audio});
      expect(offeredForms(t, WorkFilters.none), [
        WorkForm.audio,
        WorkForm.epub,
        WorkForm.pdf,
        WorkForm.notesOnly,
      ]);
    });

    test('with no named type anywhere it offers the old Book file', () {
      final w = _w('A');
      final t = WorkFilters.none.tally([w], WorkFormSets(file: {w.id}));
      expect(offeredForms(t, WorkFilters.none), [
        WorkForm.audio,
        WorkForm.file,
        WorkForm.notesOnly,
      ]);
    });

    test('a type the filter holds is offered even when no work has it', () {
      final t = WorkFilters.none.tally([
        _w('A', formats: const [epub]),
      ], WorkFormSets.none);
      const held = WorkFilters(forms: {WorkForm.mobi});
      expect(offeredForms(t, held), contains(WorkForm.mobi));
    });

    test('the counts come out against the other facets', () {
      final ws = [
        _w('A', formats: const [epub], rating: 9),
        _w('B', formats: const [epub], rating: 2),
        _w('C', formats: const [pdf], rating: 9),
      ];
      const f = WorkFilters(rating: WorkRatingFloor.four);
      final t = f.tally(ws, WorkFormSets.none);
      expect(t.forms[WorkForm.epub], 1);
      expect(t.forms[WorkForm.pdf], 1);
      expect(t.kept, 2);
    });
  });

  group('rating, own first and then inherited', () {
    final own = _w('Own', formats: const [epub], rating: 9);
    final inherited = _w(
      'Inherited',
      formats: const [epub],
      bookIn: const InheritedRating(9, 'grimmory'),
    );
    final ownBeats = _w(
      'OwnBeats',
      formats: const [epub],
      rating: 4,
      bookIn: const InheritedRating(10, 'grimmory'),
    );
    final none = _w('None', formats: const [epub]);
    final audioOnly = _w(
      'AudioOnly',
      formats: const [audiobook],
      audioRating: 9,
    );
    final both = _w(
      'Both',
      formats: const [epub, audiobook],
      rating: 5,
      audioIn: const InheritedRating(10, 'audiobookshelf'),
    );
    final all = [own, inherited, ownBeats, none, audioOnly, both];

    List<String> keep(WorkFilters f) => _t(f.apply(all, WorkFormSets.none));

    test('an inherited rating counts where there is no own', () {
      expect(
        keep(const WorkFilters(rating: WorkRatingFloor.four)),
        unorderedEquals(['Own', 'Inherited', 'AudioOnly', 'Both']),
      );
    });

    test('an own rating is not raised by a higher inherited one', () {
      // OwnBeats has 2 stars of its own and a 5 inherited: it is a 2
      expect(
        keep(const WorkFilters(rating: WorkRatingFloor.four)),
        isNot(contains('OwnBeats')),
      );
    });

    test('the book scope reads the book only and leaves out an audiobook-only work', () {
      expect(
        keep(
          const WorkFilters(
            rating: WorkRatingFloor.four,
            ratingScope: RatingScope.book,
          ),
        ),
        unorderedEquals(['Own', 'Inherited']),
      );
    });

    test(
      'the audio scope reads the audiobook only, and only works that have one',
      () {
        expect(
          keep(
            const WorkFilters(
              rating: WorkRatingFloor.four,
              ratingScope: RatingScope.audio,
            ),
          ),
          unorderedEquals(['AudioOnly', 'Both']),
        );
      },
    );

    test('no rating per scope: audio means an audiobook with none, not a work without one', () {
      expect(
        keep(
          const WorkFilters(
            rating: WorkRatingFloor.unrated,
            ratingScope: RatingScope.audio,
          ),
        ),
        isEmpty,
        reason: 'every audiobook here is rated; a book with no audiobook is not "unrated audio"',
      );
      expect(
        keep(
          const WorkFilters(
            rating: WorkRatingFloor.unrated,
            ratingScope: RatingScope.book,
          ),
        ),
        ['None'],
      );
      expect(keep(const WorkFilters(rating: WorkRatingFloor.unrated)), [
        'None',
      ]);
    });

    test('the counts follow the scope', () {
      final t = const WorkFilters(ratingScope: RatingScope.audio)
          .tally(all, WorkFormSets.none);
      expect(t.ratings[WorkRatingFloor.four], 2);
      expect(t.ratings[WorkRatingFloor.unrated], 0);
      final b = const WorkFilters(ratingScope: RatingScope.book)
          .tally(all, WorkFormSets.none);
      expect(b.ratings[WorkRatingFloor.unrated], 1);
    });

    test('the scope is kept with the filters and is part of what they are', () {
      const f = WorkFilters(
        rating: WorkRatingFloor.four,
        ratingScope: RatingScope.audio,
      );
      expect(WorkFilters.decode(f.encode()), f);
      expect(WorkFilters.decode(f.encode()).ratingScope, RatingScope.audio);
      expect(f == f.copyWith(ratingScope: RatingScope.book), isFalse);
      // filters kept before this release have no scope
      expect(
        WorkFilters.decode('{"rating":"four"}').ratingScope,
        RatingScope.any,
      );
    });

    test('a scope alone filters nothing', () {
      const f = WorkFilters(ratingScope: RatingScope.audio);
      expect(f.isEmpty, isTrue);
      expect(keep(f), hasLength(all.length));
    });

    test('the file types kept before this release read back', () {
      final f = WorkFilters.decode(
        '{"forms":["audio","file","notesOnly","epub","nonsense"]}',
      );
      expect(f.forms, {
        WorkForm.audio,
        WorkForm.file,
        WorkForm.notesOnly,
        WorkForm.epub,
      });
    });
  });
}
