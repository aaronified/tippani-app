import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';

int _n = 0;

Work _w(
  String title, {
  int? year,
  WorkKind kind = WorkKind.book,
  String status = '',
  String audioStatus = '',
  int rating = 0,
}) => Work(
  id: ++_n,
  kind: kind,
  title: title,
  creator: '',
  year: year,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(
    status: status,
    audioStatus: audioStatus,
    rating: rating,
  ),
);

List<String> _t(Iterable<Work> ws) => [for (final w in ws) w.title];

void main() {
  final meditations = _w(
    'Meditations',
    year: 180,
    status: 'reading',
    rating: 9,
  );
  final odyssey = _w('The Odyssey', year: -700, status: 'completed', rating: 8);
  final dune = _w('Dune', year: 1965, audioStatus: 'reading', rating: 0);
  final notes = _w('Tao Te Ching', year: -400, status: 'completed', rating: 10);
  final hail = _w(
    'Project Hail Mary',
    year: 2021,
    status: 'abandoned',
    rating: 6,
  );
  final nowhen = _w('Undated');
  final all = [meditations, odyssey, dune, notes, hail, nowhen];
  final sets = WorkFormSets(
    audio: {meditations.id, odyssey.id, dune.id},
    file: {meditations.id, hail.id},
  );

  test('eras step at the same years the screen says', () {
    expect(eraOfYear(499), WorkEra.ancient);
    expect(eraOfYear(500), WorkEra.medieval);
    expect(eraOfYear(1499), WorkEra.medieval);
    expect(eraOfYear(1500), WorkEra.earlyModern);
    expect(eraOfYear(1799), WorkEra.earlyModern);
    expect(eraOfYear(1800), WorkEra.c1800s);
    expect(eraOfYear(1949), WorkEra.to1949);
    expect(eraOfYear(1950), WorkEra.late1900s);
    expect(eraOfYear(1999), WorkEra.late1900s);
    expect(eraOfYear(2000), WorkEra.since2000);
    expect(eraOfYear(-2100), WorkEra.ancient, reason: 'BCE is before 500');
    expect(eraOfYear(null), WorkEra.noYear);
  });

  test('a work with no audio, file or video is notes only', () {
    expect(sets.formsOf(notes), {WorkForm.notesOnly});
    expect(sets.formsOf(meditations), {WorkForm.audio, WorkForm.file});
    expect(
      const WorkFormSets(video: {1}).formsOf(_w('x')..toString()),
      isNot(contains(WorkForm.audio)),
    );
  });

  test('no filters keep everything', () {
    expect(WorkFilters.none.apply(all, sets), same(all));
    expect(WorkFilters.none.isEmpty, isTrue);
  });

  test('within a facet choices add', () {
    final f = const WorkFilters(forms: {WorkForm.file, WorkForm.notesOnly});
    expect(_t(f.apply(all, sets)), [
      'Meditations',
      'Tao Te Ching',
      'Project Hail Mary',
      'Undated',
    ]);
  });

  test('between facets choices narrow', () {
    final f = const WorkFilters(
      forms: {WorkForm.audio},
      states: {WorkState.finished},
    );
    expect(_t(f.apply(all, sets)), ['The Odyssey']);
  });

  test('an audiobook the reader has started counts for its state', () {
    final f = const WorkFilters(states: {WorkState.active});
    expect(_t(f.apply(all, sets)), ['Meditations', 'Dune']);
    // a book with no audiobook is not "started" because its audio status is blank
    final notStarted = const WorkFilters(states: {WorkState.notStarted});
    expect(_t(notStarted.apply(all, sets)), ['Undated']);
  });

  test('a rating keeps that many half stars and up; unrated keeps none', () {
    expect(
      _t(const WorkFilters(rating: WorkRatingFloor.four).apply(all, sets)),
      ['Meditations', 'The Odyssey', 'Tao Te Ching'],
    );
    expect(
      _t(const WorkFilters(rating: WorkRatingFloor.fourHalf).apply(all, sets)),
      ['Meditations', 'Tao Te Ching'],
    );
    expect(
      _t(const WorkFilters(rating: WorkRatingFloor.unrated).apply(all, sets)),
      ['Dune', 'Undated'],
    );
  });

  test('a work with no year is only in the No year era', () {
    expect(_t(const WorkFilters(eras: {WorkEra.noYear}).apply(all, sets)), [
      'Undated',
    ]);
    expect(_t(const WorkFilters(eras: {WorkEra.ancient}).apply(all, sets)), [
      'Meditations',
      'The Odyssey',
      'Tao Te Ching',
    ]);
  });

  test('the Catalogue kind facet keeps the kinds chosen', () {
    final film = _w('Casablanca', kind: WorkKind.film, year: 1942);
    final game = _w('Hades', kind: WorkKind.game, year: 2020);
    final f = const WorkFilters(kinds: {WorkKind.film, WorkKind.game});
    expect(_t(f.apply([film, game, meditations], sets)), [
      'Casablanca',
      'Hades',
    ]);
  });

  group('counts', () {
    test('count what each choice would give with the other facets applied', () {
      final f = const WorkFilters(states: {WorkState.finished});
      final t = f.tally(all, sets);
      expect(t.kept, 2, reason: 'Odyssey and Tao are finished');
      // forms among the finished works only
      expect(t.forms[WorkForm.audio], 1);
      expect(t.forms[WorkForm.notesOnly], 1);
      expect(t.forms[WorkForm.file], 0);
      // a facet's own choice is left out of its own counts, so another state shows what it would bring in
      expect(t.states[WorkState.active], 2);
      expect(t.states[WorkState.finished], 2);
      expect(t.states[WorkState.abandoned], 1);
    });

    test('the counts of a facet add up to the works that pass the others', () {
      final t = WorkFilters.none.tally(all, sets);
      expect(t.kept, all.length);
      expect(t.eras.values.fold<int>(0, (a, b) => a + b), all.length);
      expect(t.ratings[WorkRatingFloor.any], all.length);
      expect(t.ratings[WorkRatingFloor.unrated], 2);
      expect(t.ratings[WorkRatingFloor.four], 3);
    });

    test('a count matches the list the choice gives', () {
      final base = const WorkFilters(forms: {WorkForm.audio});
      final t = base.tally(all, sets);
      for (final e in WorkEra.values) {
        final listed = base.copyWith(eras: {e}).apply(all, sets).length;
        expect(t.eras[e], listed, reason: e.name);
      }
    });
  });

  group('lenses', () {
    test('the Library and the Catalogue have their own', () {
      expect(WorkLens.of(catalogue: false), contains(WorkLens.audiobooks));
      expect(
        WorkLens.of(catalogue: false),
        isNot(contains(WorkLens.unwatched)),
      );
      expect(WorkLens.of(catalogue: true), contains(WorkLens.watchingNow));
    });

    test('pressing one sets its filters and pressing it again clears them', () {
      final on = WorkLens.audiobooks.pressed(WorkFilters.none);
      expect(on, WorkLens.audiobooks.filters);
      expect(WorkLens.audiobooks.pressed(on), WorkFilters.none);
      // changing a choice turns the lens off, because the filters no longer equal it
      expect(
        on.toggleState(WorkState.paused),
        isNot(WorkLens.audiobooks.filters),
      );
    });

    test('pressing another lens replaces the first', () {
      final first = WorkLens.audiobooks.pressed(WorkFilters.none);
      expect(WorkLens.notesOnly.pressed(first), WorkLens.notesOnly.filters);
    });
  });

  group('keeping the choice', () {
    test('what is encoded decodes to the same filters', () {
      final f = const WorkFilters(
        forms: {WorkForm.audio, WorkForm.notesOnly},
        states: {WorkState.paused},
        eras: {WorkEra.medieval, WorkEra.noYear},
        kinds: {WorkKind.film},
        rating: WorkRatingFloor.threeHalf,
      );
      expect(WorkFilters.decode(f.encode()), f);
      expect(WorkFilters.decode(f.encode()).hashCode, f.hashCode);
    });

    test('nothing, rubbish or an unknown name gives what can be read', () {
      expect(WorkFilters.decode(null), WorkFilters.none);
      expect(WorkFilters.decode('not json'), WorkFilters.none);
      expect(WorkFilters.decode('[1]'), WorkFilters.none);
      expect(
        WorkFilters.decode('{"forms":["audio","hologram"],"rating":"nine"}'),
        const WorkFilters(forms: {WorkForm.audio}),
      );
    });

    test('toggling a rating twice clears it', () {
      final on = WorkFilters.none.toggleRating(WorkRatingFloor.four);
      expect(on.rating, WorkRatingFloor.four);
      expect(on.toggleRating(WorkRatingFloor.four).rating, WorkRatingFloor.any);
      expect(on.choices, 1);
      expect(on.facetsSet, 1);
    });
  });
}
