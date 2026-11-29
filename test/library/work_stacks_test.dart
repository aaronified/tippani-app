import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_stacks.dart';

int _n = 0;

Work _w(
  String title, {
  String series = '',
  WorkKind kind = WorkKind.book,
  String creator = '',
  String status = '',
}) => Work(
  id: ++_n,
  kind: kind,
  title: title,
  creator: creator,
  year: null,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(series: series, status: status),
);

List<String> _shape(List<ShelfItem> items) => [
  for (final i in items)
    switch (i) {
      SingleWork(:final work) => work.title,
      WorkStack(:final name, :final works) => '[$name:${works.length}]',
    },
];

void main() {
  group('what is a show', () {
    test('the series without its number, and the number', () {
      final w = _w('Troy', series: 'Mythos #3');
      expect(seriesNameOf(w), 'Mythos');
      expect(seriesNumberOf(w), 3);
      expect(seriesNumberOf(_w('x', series: 'Mythos')), isNull);
      expect(seriesNameOf(_w('x')), '');
      expect(seriesNumberOf(_w('x', series: 'Dickens #0')), 0);
      expect(seriesNumberOf(_w('x', series: 'Show #2.5')), 2.5);
    });

    test('episode titles', () {
      expect(isEpisodeTitle('Ep. 1: What Is a Dinosaur?'), isTrue);
      expect(isEpisodeTitle('Episode 12'), isTrue);
      expect(isEpisodeTitle('Part 2'), isTrue);
      expect(isEpisodeTitle('Epic Tales'), isFalse);
      expect(isEpisodeTitle('Troy'), isFalse);
    });
  });

  group('stacking', () {
    final ep1 = _w('Ep. 1: Respect', series: 'Michael Caine: Gangs #3');
    final main = _w('Michael Caine: Gangs', series: 'Michael Caine: Gangs #3');
    final mythos = _w('Mythos', series: 'Mythos #1');
    final heroes = _w('Heroes', series: 'Mythos #2');
    final troy = _w('Troy', series: 'Mythos #3');
    final alone = _w('Wuthering Heights');

    test('episodes of a show always stack, series books only when asked', () {
      final all = [ep1, mythos, alone, main, heroes, troy];
      expect(_shape(stackWorks(all)), [
        '[Michael Caine: Gangs:2]',
        'Mythos',
        'Wuthering Heights',
        'Heroes',
        'Troy',
      ]);
      expect(_shape(stackWorks(all, series: true)), [
        '[Michael Caine: Gangs:2]',
        '[Mythos:3]',
        'Wuthering Heights',
      ]);
    });

    test(
      'a pile stands where its first work stood, in series order inside',
      () {
        final items = stackWorks([troy, alone, mythos, heroes], series: true);
        expect(_shape(items), ['[Mythos:3]', 'Wuthering Heights']);
        final s = items.first as WorkStack;
        expect(
          [for (final w in s.works) w.title],
          ['Mythos', 'Heroes', 'Troy'],
        );
        expect(s.first.title, 'Mythos');
        expect(s.episodes, isFalse);
      },
    );

    test('a show with one work is not a stack', () {
      final lone = _w(
        'Ep. 1: What is Sleep?',
        series: 'Sleeping with David Baddiel #3',
      );
      expect(_shape(stackWorks([lone, alone], series: true)), [
        'Ep. 1: What is Sleep?',
        'Wuthering Heights',
      ]);
    });

    test(
      'an episode stack says episodes, and the finished ones are counted',
      () {
        final done = _w('Ep. 2: Next', series: 'Show #1', status: 'completed');
        final items = stackWorks([_w('Ep. 1: First', series: 'Show #1'), done]);
        final s = items.single as WorkStack;
        expect(s.episodes, isTrue);
        expect(s.finished, 1);
      },
    );

    test('the show is matched without regard to letter case', () {
      final items = stackWorks([
        _w('Ep. 1', series: 'the show #1'),
        _w('Ep. 2', series: 'The Show #2'),
      ]);
      expect(items.single, isA<WorkStack>());
    });

    test('films and games are never piled', () {
      final f1 = _w('Alien', series: 'Alien #1', kind: WorkKind.film);
      final f2 = _w('Aliens', series: 'Alien #2', kind: WorkKind.film);
      expect(_shape(stackWorks([f1, f2], series: true)), ['Alien', 'Aliens']);
    });

    test('the makers on a pile are named once each', () {
      final s =
          stackWorks([
                _w('A', series: 'S #1', creator: 'Fry'),
                _w('B', series: 'S #2', creator: 'Fry'),
                _w('C', series: 'S #3', creator: 'Other'),
              ], series: true).single
              as WorkStack;
      expect(s.creators, 'Fry, Other');
    });
  });
}
