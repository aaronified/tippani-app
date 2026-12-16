import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/screens/works_view.dart';

int _n = 0;

Work _w(
  String title, {
  int? year,
  String creator = '',
  String status = '',
  String series = '',
}) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: creator,
  year: year,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(status: status, series: series),
);

void main() {
  final dune = _w('Dune', year: 1965, creator: 'Frank Herbert');
  final omens = _w(
    'Good Omens',
    year: 1990,
    creator: 'Terry Pratchett & Neil Gaiman',
    status: 'reading',
  );
  final colour = _w(
    'The Colour of Magic',
    year: 1983,
    creator: 'Terry Pratchett',
    series: 'Discworld #1',
  );
  final all = [dune, omens, colour];

  Future<List<WorkFilters>> open(
    WidgetTester tester, {
    WorkFacet? facet,
    WorkFilters filters = WorkFilters.none,
  }) async {
    final seen = <WorkFilters>[];
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: WorkFilterDock(
              catalogue: false,
              filters: filters,
              onOpen: (anchor, f) => f == null
                  ? showWorkFilterSheet(
                      anchor,
                      works: all,
                      sets: const WorkFormSets(),
                      filters: filters,
                      catalogue: false,
                      onChanged: seen.add,
                    )
                  : showWorkFilterDropdown(
                      anchor,
                      works: all,
                      sets: const WorkFormSets(),
                      filters: filters,
                      catalogue: false,
                      onChanged: seen.add,
                      facet: f,
                    ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(
      find.byKey(
        ValueKey(facet == null ? 'works-filters' : 'works-dock-${facet.name}'),
      ),
    );
    await tester.pumpAndSettle();
    return seen;
  }

  testWidgets(
    'a dock button opens only its own filter, with Clear and a Show button',
    (tester) async {
      final seen = await open(tester, facet: WorkFacet.state);
      expect(find.byKey(const ValueKey('filter-state-active')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('filter-era-1900..1999')),
        findsNothing,
        reason: 'the other filters are not in it',
      );
      expect(
        find.byKey(const ValueKey('filter-count')),
        findsNothing,
        reason: 'a dropdown has no sheet header',
      );
      expect(find.byKey(const ValueKey('filter-show')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('filter-state-active')));
      await tester.pumpAndSettle();
      expect(seen.last.states, {WorkState.active});
      expect(find.byKey(const ValueKey('filter-show-text')), findsOneWidget);
    },
  );

  testWidgets(
    'the Filters button opens the whole sheet, with the live count and a chip for each choice',
    (tester) async {
      await open(
        tester,
        filters: WorkFilters.none.toggleState(WorkState.active),
      );
      expect(
        find.byKey(const ValueKey('filter-era-1900..1999')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('filter-count')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('filter-count'))).data,
        '1',
      );
      expect(
        find.byKey(const ValueKey('sheet-chip-state-active')),
        findsOneWidget,
      );
      await tester.tap(
        find
            .byKey(const ValueKey('sheet-chip-state-active'))
            .hitTestable()
            .first,
        warnIfMissed: false,
      );
    },
  );

  test('a book with two authors is in the stack of each', () {
    final groups = groupWorks(all, WorkGroup.creator, labelOf: (k) => k);
    final by = {
      for (final g in groups) g.title: g.works.map((w) => w.title).toList(),
    };
    expect(
      by['Terry Pratchett'],
      containsAll(['Good Omens', 'The Colour of Magic']),
    );
    expect(by['Neil Gaiman'], ['Good Omens']);
    expect(by.containsKey('Terry Pratchett & Neil Gaiman'), isFalse);
  });

  test('stacks by era and by series', () {
    final eras = groupWorks(all, WorkGroup.era, labelOf: (k) => k);
    expect(eras.map((g) => g.title), ['1900..1999']);
    final series = groupWorks(
      all,
      WorkGroup.series,
      labelOf: (k) => k.isEmpty ? 'none' : k,
    );
    expect(
      {for (final g in series) g.title: g.works.length},
      {'Discworld': 1, 'none': 2},
    );
  });
}
