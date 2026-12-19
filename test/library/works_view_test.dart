import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/works_view.dart';

int _n = 0;

Work _w(
  String title, {
  String creator = '',
  int? year,
  String language = '',
  WorkKind kind = WorkKind.book,
  String status = '',
  int progress = 0,
  List<String> genres = const [],
  int added = 0,
  String series = '',
}) => Work(
  id: ++_n,
  kind: kind,
  title: title,
  creator: creator,
  year: year,
  language: language,
  createdAt: DateTime.utc(2026, 1, 1).add(Duration(days: added)),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(
    status: status,
    progress: progress,
    genres: genres,
    series: series,
  ),
);

List<String> _titles(List<Work> ws) => [for (final w in ws) w.title];

void main() {
  final dune = _w(
    'Dune',
    creator: 'Herbert',
    year: 1965,
    language: 'en',
    status: 'reading',
    progress: 40,
    genres: ['Sci-fi'],
    added: 3,
  );
  final emma = _w(
    'Emma',
    creator: 'Austen',
    year: 1815,
    language: 'en',
    status: 'completed',
    genres: ['Romance'],
    added: 1,
  );
  final walden = _w('Walden', creator: 'Thoreau', year: 1854, added: 2);
  final aeneid = _w('aeneid', creator: 'Virgil', status: 'abandoned', added: 4);
  final all = [dune, emma, walden, aeneid];

  group('ordering', () {
    test('by title, ignoring capitals', () {
      expect(_titles(sortWorks(all, WorkSort.title)), [
        'aeneid',
        'Dune',
        'Emma',
        'Walden',
      ]);
    });

    test('by maker', () {
      expect(_titles(sortWorks(all, WorkSort.creator)), [
        'Emma',
        'Dune',
        'Walden',
        'aeneid',
      ]);
    });

    test('by year, a work with no year last either way', () {
      expect(_titles(sortWorks(all, WorkSort.yearNewest)), [
        'Dune',
        'Walden',
        'Emma',
        'aeneid',
      ]);
      expect(_titles(sortWorks(all, WorkSort.yearOldest)), [
        'Emma',
        'Walden',
        'Dune',
        'aeneid',
      ]);
    });

    test('by when it was added, newest first', () {
      expect(_titles(sortWorks(all, WorkSort.added)), [
        'aeneid',
        'Dune',
        'Walden',
        'Emma',
      ]);
    });

    test('never changes the list it is given', () {
      final before = _titles(all);
      sortWorks(all, WorkSort.yearNewest);
      expect(_titles(all), before);
    });
  });

  group('grouping', () {
    String label(String k) => k.isEmpty ? '(none)' : k;

    test('by decade, newest first, "none" last', () {
      final g = groupWorks(all, WorkGroup.decade, labelOf: label);
      expect([for (final x in g) x.title], ['1960', '1850', '1810', '(none)']);
    });

    test('by where the reader is: in progress first, then not started, then finished', () {
      final g = groupWorks(all, WorkGroup.status, labelOf: label);
      expect(
        [for (final x in g) x.title],
        ['inprogress', '(none)', 'completed', 'abandoned'],
      );
      expect(_titles(g.first.works), ['Dune']);
    });

    test('by genre, with the genreless last', () {
      final g = groupWorks(all, WorkGroup.genre, labelOf: label);
      expect([for (final x in g) x.title], ['Romance', 'Sci-fi', '(none)']);
      expect(_titles(g.last.works), ['Walden', 'aeneid']);
    });

    test('none is one heading-less group, in the order given', () {
      final g = groupWorks(all, WorkGroup.none, labelOf: label);
      expect(g, hasLength(1));
      expect(g.single.title, '');
      expect(_titles(g.single.works), _titles(all));
    });
  });

  group('the shelf filter', () {
    test('keeps what each word says', () {
      expect(_titles(all.where(WorkShelfFilter.inProgress.keeps).toList()), [
        'Dune',
      ]);
      expect(_titles(all.where(WorkShelfFilter.notStarted.keeps).toList()), [
        'Walden',
      ]);
      expect(_titles(all.where(WorkShelfFilter.finished.keeps).toList()), [
        'Emma',
      ]);
      expect(_titles(all.where(WorkShelfFilter.abandoned.keeps).toList()), [
        'aeneid',
      ]);
      expect(all.where(WorkShelfFilter.all.keeps), hasLength(4));
    });

    test(
      'a film is in progress when it is being watched, a game when played',
      () {
        final film = _w('Casablanca', kind: WorkKind.film, status: 'watching');
        final game = _w('Hades', kind: WorkKind.game, status: 'playing');
        final book = _w('B', status: 'watching');
        expect(WorkShelfFilter.inProgress.keeps(film), isTrue);
        expect(WorkShelfFilter.inProgress.keeps(game), isTrue);
        expect(
          WorkShelfFilter.inProgress.keeps(book),
          isFalse,
          reason: 'a book is read, not watched',
        );
      },
    );
  });

  group('the view', () {
    Future<void> open(
      WidgetTester tester, {
      List<Work>? works,
      List<Work>? opened,
      Map<int, int> quoteCounts = const {},
      String section = 'books',
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorksView(
              works: works ?? all,
              onOpen: (w) => opened?.add(w),
              sectionKey: section,
              quoteCounts: quoteCounts,
              prefs: prefs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists the works by title, with their count', (tester) async {
      await open(tester);
      expect(find.byType(WorkTile), findsNWidgets(4));
      expect(find.text('4 works'), findsOneWidget);
      final first = tester.widget<WorkTile>(find.byType(WorkTile).first);
      expect(first.work.title, 'aeneid');
    });

    testWidgets('titles with numbers are listed in counting order', (
      tester,
    ) async {
      await open(
        tester,
        works: [
          _w('Episode 10'),
          _w('Episode 9'),
          _w('Episode 100'),
          _w('Episode 1'),
        ],
      );
      final shown = [
        for (final e in find.byType(WorkTile).evaluate())
          (e.widget as WorkTile).work.title,
      ];
      expect(shown, ['Episode 1', 'Episode 9', 'Episode 10', 'Episode 100']);
    });

    testWidgets(
      'a filter keeps some, says how many of the whole, and can be undone',
      (tester) async {
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('works-dock-state')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('filter-state-finished')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('filter-show')));
        await tester.pumpAndSettle();
        expect(find.byType(WorkTile), findsOneWidget);
        expect(find.text('1 of 4 works'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('works-clear')));
        await tester.pumpAndSettle();
        expect(find.byType(WorkTile), findsNWidgets(4));
      },
    );

    testWidgets('a filter with nothing in it says so, and clears', (
      tester,
    ) async {
      await open(tester, works: [walden]);
      await tester.tap(find.byKey(const ValueKey('works-dock-state')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-state-paused')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-show')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsNothing);
      expect(find.textContaining('No works match'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('works-empty-clear')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsOneWidget);
    });

    testWidgets('sorting and grouping are chosen from the menus', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('works-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decade').last);
      await tester.pumpAndSettle();
      expect(find.text('1960s'), findsOneWidget);
      expect(find.text('1850s'), findsOneWidget);
      expect(find.text('Year unknown'), findsOneWidget);

      // back to one list, then newest added first: the order changes from A-Z to by date
      await tester.tap(find.byKey(const ValueKey('works-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No grouping').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<WorkTile>(find.byType(WorkTile).first).work.title,
        'aeneid',
      );
      await tester.tap(find.byKey(const ValueKey('works-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Year, oldest first').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<WorkTile>(find.byType(WorkTile).first).work.title,
        'Emma',
      );
    });

    testWidgets('a group folds shut and open again from its heading', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('works-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decade').last);
      await tester.pumpAndSettle();
      final before = find.byType(WorkTile).evaluate().length;
      await tester.tap(find.byKey(const ValueKey('works-group-1960s')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile).evaluate().length, lessThan(before));
      expect(find.text('1960s'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('works-group-1960s')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile).evaluate().length, before);
    });

    testWidgets(
      'episodes stack by themselves, series on the chip, and a pile opens',
      (tester) async {
        final opened = <Work>[];
        final ep1 = _w('Ep. 1: Respect', series: 'Gangs #3');
        final main = _w('Gangs', series: 'Gangs #3');
        final a = _w('Mythos', series: 'Mythos #1');
        final b = _w('Heroes', series: 'Mythos #2');
        await open(tester, works: [ep1, main, a, b, dune], opened: opened);
        // episodes are stacked, the Mythos books are not yet
        expect(find.byKey(const ValueKey('stack-Gangs')), findsOneWidget);
        // a book read in parts counts parts, not episodes (ADR-0120)
        expect(find.text('2 parts'), findsOneWidget);
        expect(find.byKey(const ValueKey('stack-Mythos')), findsNothing);
        expect(find.byType(WorkTile), findsNWidgets(3));
        // the chip gathers the series
        await tester.tap(find.byKey(const ValueKey('works-stack')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stack-Mythos')), findsOneWidget);
        expect(find.byType(WorkTile), findsOneWidget);
        // a pile opens as its works in series order, and one opens as usual
        await tester.tap(find.byKey(const ValueKey('stack-Mythos')));
        await tester.pumpAndSettle();
        expect(find.byType(WorkTile), findsNWidgets(2));
        expect(
          [
            for (final t in tester.widgetList<WorkTile>(find.byType(WorkTile)))
              t.work.title,
          ],
          ['Mythos', 'Heroes'],
        );
        await tester.tap(find.text('Heroes'));
        await tester.pumpAndSettle();
        expect(opened.single.title, 'Heroes');
      },
    );

    testWidgets(
      'a 200-episode show is one card in the Catalogue that opens its episodes',
      (tester) async {
        final opened = <Work>[];
        final episodes = [
          for (var i = 200; i >= 1; i--)
            _w(
              'Episode $i: The ${i}th Hour',
              kind: WorkKind.show,
              series: 'The Endless Show #$i',
            ),
        ];
        final alien = _w('Alien', kind: WorkKind.film, series: 'Alien #1');
        final aliens = _w('Aliens', kind: WorkKind.film, series: 'Alien #2');
        final zodiac = _w('Zodiac', kind: WorkKind.film);
        await open(
          tester,
          works: [zodiac, ...episodes, aliens, alien],
          opened: opened,
          section: 'catalogue',
          quoteCounts: {episodes[0].id: 3, episodes[5].id: 4},
        );
        // one card for the show, the films each their own, in the order of the names the cards print
        expect(find.byKey(const ValueKey('stack-The Endless Show')), findsOne);
        expect(
          [
            for (final t
                in find
                    .byWidgetPredicate(
                      (w) =>
                          w is Text &&
                          const {
                            'Alien',
                            'Aliens',
                            'The Endless Show',
                            'Zodiac',
                          }.contains(w.data),
                    )
                    .evaluate())
              (t.widget as Text).data,
          ],
          ['Alien', 'Aliens', 'The Endless Show', 'Zodiac'],
        );
        expect(find.byType(WorkTile), findsNWidgets(3));
        // the card reads as a work's card does: its count, its quotes, its kind and the chevron
        final card = find.byKey(const ValueKey('stack-The Endless Show'));
        Finder inCard(Finder f) => find.descendant(of: card, matching: f);
        expect(inCard(find.text('200 episodes')), findsOne);
        expect(inCard(find.text('Quotes only · 7')), findsOne);
        expect(inCard(find.text('SHOW')), findsOne);
        expect(inCard(find.byIcon(Ti.chevronRight)), findsOne);
        // a tap opens the episodes, first to last
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.textContaining('200 episodes'), findsOne);
        expect(
          tester.widget<WorkTile>(find.byType(WorkTile).first).work.title,
          'Episode 1: The 1th Hour',
        );
        await tester.tap(find.text('Episode 1: The 1th Hour'));
        await tester.pumpAndSettle();
        expect(opened.single.title, 'Episode 1: The 1th Hour');
      },
    );

    testWidgets('the stack and view buttons draw their icons like the rest', (
      tester,
    ) async {
      await open(tester, works: [dune]);
      final onSurface = Theme.of(
        tester.element(find.byKey(const ValueKey('works-stack'))),
      ).colorScheme.onSurface;
      for (final k in ['works-stack', 'works-view']) {
        final b = tester.widget<IconButton>(find.byKey(ValueKey(k)));
        expect(b.style?.foregroundColor?.resolve({}), onSurface, reason: k);
      }
    });

    testWidgets(
      'the grid shows a pile with its count, and the chip is remembered',
      (tester) async {
        final a = _w('Mythos', series: 'Mythos #1');
        final b = _w('Heroes', series: 'Mythos #2');
        await open(tester, works: [a, b, dune]);
        await tester.tap(find.byKey(const ValueKey('works-view')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stack-Mythos')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('works-stack')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stack-Mythos')), findsOneWidget);
        expect(find.text('2 books'), findsOneWidget);
        final p = await SharedPreferences.getInstance();
        expect(
          p.getKeys().any((k) => k.endsWith('stack') && p.getBool(k) == true),
          isTrue,
        );
      },
    );

    testWidgets('covers: the grid shows every work, and one opens', (
      tester,
    ) async {
      final opened = <Work>[];
      await open(tester, opened: opened);
      await tester.tap(find.byKey(const ValueKey('works-view')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsNothing);
      expect(find.byKey(ValueKey('cover-${dune.id}')), findsOneWidget);
      // the shelf status rides on the cover
      expect(find.textContaining('Reading'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('cover-${dune.id}')));
      expect(opened.single.title, 'Dune');
    });

    testWidgets(
      'selecting many: a long press picks, and the pick is marked in both views',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final longPressed = <Work>[];
        var picked = <int>{};
        Future<void> pump() async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: WorksView(
                  works: all,
                  onOpen: (_) {},
                  onLongPress: longPressed.add,
                  selected: picked,
                  sectionKey: 'books',
                  prefs: prefs,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await pump();
        await tester.longPress(find.byType(WorkTile).first);
        expect(longPressed.single.title, 'aeneid');
        picked = {aeneid.id};
        await pump();
        expect(
          tester
              .widgetList<WorkTile>(find.byType(WorkTile))
              .where((t) => t.selected)
              .single
              .work
              .title,
          'aeneid',
        );
        await tester.tap(find.byKey(const ValueKey('works-view')));
        await tester.pumpAndSettle();
        expect(find.byIcon(Ti.circleCheckFilled), findsOneWidget);
        await tester.longPress(find.byKey(ValueKey('cover-${dune.id}')));
        expect(longPressed.last.title, 'Dune');
      },
    );

    testWidgets('the choices are kept for the next visit', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('works-view')));
      await tester.tap(find.byKey(const ValueKey('works-dock-state')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-state-finished')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-show')));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('library_books_grid'), isTrue);
      expect(
        WorkFilters.decode(prefs.getString('library_books_filters')).states,
        {WorkState.finished},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorksView(
              works: all,
              onOpen: (_) {},
              sectionKey: 'books',
              prefs: prefs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('cover-${emma.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('cover-${dune.id}')), findsNothing);
    });
  });
}
