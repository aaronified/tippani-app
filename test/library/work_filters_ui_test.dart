import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/era_bands.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/screens/status_bar.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/screens/works_view.dart';

int _n = 0;

Work _w(
  String title, {
  int? year,
  WorkKind kind = WorkKind.book,
  String status = '',
  int progress = 0,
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
  details: WorkDetails(status: status, progress: progress, rating: rating),
);

void main() {
  final meditations = _w(
    'Meditations',
    year: 180,
    status: 'reading',
    progress: 62,
    rating: 9,
  );
  final odyssey = _w('The Odyssey', year: -700, status: 'completed', rating: 8);
  final dune = _w('Dune', year: 1965);
  final hail = _w('Project Hail Mary', year: 2021, status: 'abandoned');
  final all = [meditations, odyssey, dune, hail];
  final sets = WorkFormSets(
    audio: {meditations.id, odyssey.id},
    file: {meditations.id},
  );

  Future<void> sheet(
    WidgetTester tester, {
    WorkFilters filters = WorkFilters.none,
    bool catalogue = false,
    List<Work>? works,
    List<WorkFilters>? seen,
    WorkFacet? focus,
    Size size = const Size(800, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showWorkFilterSheet(
                context,
                works: works ?? all,
                sets: sets,
                filters: filters,
                catalogue: catalogue,
                onChanged: (f) => seen?.add(f),
                focus: focus,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('the sheet', () {
    testWidgets(
      'at 150% text on a phone the names under the era bars are whole words',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await sheet(
          tester,
          size: const Size(412, 1600),
          focus: WorkFacet.era,
          works: [
            for (final y in [-700, 600, 1600, 1850, 1925, 1965, 1995, 2021])
              _w('Year $y', year: y),
          ],
        );
        final bars = find.byWidgetPredicate(
          (w) =>
              w is InkWell &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('filter-era-'),
        );
        expect(bars, findsWidgets);
        for (final bar in bars.evaluate()) {
          final words = find
              .descendant(
                of: find.byWidget(bar.widget),
                matching: find.byType(Text),
              )
              .last;
          final paragraph = tester.renderObject<RenderParagraph>(words);
          expect(
            paragraph.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.size.width + 0.5),
            reason:
                '${paragraph.text.toPlainText()}: a word broken across lines',
          );
        }
      },
    );

    testWidgets('offers file type, state, era and rating on the Library', (
      tester,
    ) async {
      await sheet(tester);
      expect(find.byKey(const ValueKey('filter-form-audio')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-state-active')), findsOneWidget);
      expect(
        find.byKey(ValueKey('filter-era-${EraBand.ancient.key}')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('filter-rating-four')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-kind-film')), findsNothing);
      expect(find.text('Show 4 works'), findsOneWidget);
    });

    testWidgets('offers kind instead of file type on the Catalogue', (
      tester,
    ) async {
      await sheet(tester, catalogue: true);
      expect(find.byKey(const ValueKey('filter-kind-film')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-form-audio')), findsNothing);
      expect(find.text('Watching or playing'), findsOneWidget);
    });

    testWidgets('pressing a choice changes the screen behind and the count', (
      tester,
    ) async {
      final seen = <WorkFilters>[];
      await sheet(tester, seen: seen);
      await tester.tap(find.byKey(const ValueKey('filter-form-audio')));
      await tester.pumpAndSettle();
      expect(seen.single.forms, {WorkForm.audio});
      expect(find.text('Show 2 works'), findsOneWidget);
      // narrowing across facets
      await tester.tap(find.byKey(const ValueKey('filter-state-finished')));
      await tester.pumpAndSettle();
      expect(find.text('Show 1 work'), findsOneWidget);
      // pressing the same choice again takes it back
      await tester.tap(find.byKey(const ValueKey('filter-state-finished')));
      await tester.pumpAndSettle();
      expect(find.text('Show 2 works'), findsOneWidget);
      expect(seen.last.states, isEmpty);
    });

    testWidgets('option counts are what the press would give', (tester) async {
      await sheet(tester, filters: const WorkFilters(forms: {WorkForm.audio}));
      final chip = tester.widget<FilterChip>(
        find.byKey(const ValueKey('filter-state-finished')),
      );
      // one of the two audio works is finished
      expect(
        find.descendant(of: find.byWidget(chip), matching: find.text('1')),
        findsOneWidget,
      );
    });

    testWidgets('Clear takes every choice back', (tester) async {
      final seen = <WorkFilters>[];
      await sheet(
        tester,
        filters: const WorkFilters(
          states: {WorkState.finished},
          rating: WorkRatingFloor.four,
        ),
        seen: seen,
      );
      await tester.tap(find.byKey(const ValueKey('filter-clear')));
      await tester.pumpAndSettle();
      expect(seen.single, WorkFilters.none);
      expect(find.text('Show 4 works'), findsOneWidget);
    });

    testWidgets('a rating is one choice, and pressing it again clears it', (
      tester,
    ) async {
      final seen = <WorkFilters>[];
      await sheet(tester, seen: seen);
      await tester.tap(find.byKey(const ValueKey('filter-rating-four')));
      await tester.pumpAndSettle();
      expect(seen.last.rating, WorkRatingFloor.four);
      await tester.tap(find.byKey(const ValueKey('filter-rating-fourHalf')));
      await tester.pumpAndSettle();
      expect(seen.last.rating, WorkRatingFloor.fourHalf);
      await tester.tap(find.byKey(const ValueKey('filter-rating-fourHalf')));
      await tester.pumpAndSettle();
      expect(seen.last.rating, WorkRatingFloor.any);
    });

    testWidgets('an era bar chooses its era; No year shows only when needed', (
      tester,
    ) async {
      final seen = <WorkFilters>[];
      await sheet(tester, seen: seen);
      expect(find.byKey(const ValueKey('filter-era-none')), findsNothing);
      expect(
        find.text('Ancient (before 500)'),
        findsOneWidget,
        reason: 'a coarse era names its years',
      );
      await tester.tap(
        find.byKey(ValueKey('filter-era-${EraBand.ancient.key}')),
      );
      await tester.pumpAndSettle();
      expect(seen.single.eras, {EraBand.ancient});
      expect(find.text('Show 2 works'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await sheet(tester, works: [...all, _w('Undated')]);
      expect(find.byKey(const ValueKey('filter-era-none')), findsOneWidget);
    });
  });

  group('on the screen', () {
    Future<SharedPreferences> open(
      WidgetTester tester, {
      Map<String, Object> saved = const {},
      String section = 'books',
      List<Work>? works,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(saved);
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorksView(
              works: works ?? all,
              onOpen: (_) {},
              sectionKey: section,
              prefs: prefs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return prefs;
    }

    testWidgets('a lens sets filters, shows them as chips, and clears', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('works-lens-readingNow')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsOneWidget);
      expect(find.text('1 of 4 works'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('works-chip-state-active')),
        findsOneWidget,
      );
      // the badge on the dock shows what is set
      expect(find.byKey(const ValueKey('dock-badge')), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('works-lens-readingNow')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsNWidgets(4));
      expect(find.byKey(const ValueKey('works-clear')), findsNothing);
    });

    testWidgets('a chip takes one choice away and Clear all takes the rest', (
      tester,
    ) async {
      await open(
        tester,
        saved: {
          PreferenceScope.instance.key(
            PrefKeys.library('books', 'filters'),
          ): const WorkFilters(
            states: {WorkState.finished, WorkState.abandoned},
          ).encode(),
        },
      );
      expect(find.byType(WorkTile), findsNWidgets(2));
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('works-chip-state-abandoned')),
          matching: find.byIcon(Ti.x),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('works-clear')));
      await tester.pumpAndSettle();
      expect(find.byType(WorkTile), findsNWidgets(4));
    });

    testWidgets('the choice is kept for the next visit, per section', (
      tester,
    ) async {
      final prefs = await open(tester);
      await tester.tap(find.byKey(const ValueKey('works-lens-notesOnly')));
      await tester.pumpAndSettle();
      final key = prefs.getKeys().firstWhere((k) => k.endsWith('filters'));
      expect(WorkFilters.decode(prefs.getString(key)).forms, {
        WorkForm.notesOnly,
      });
    });

    testWidgets('the old row of state chips carries over as a state', (
      tester,
    ) async {
      final old = PreferenceScope.instance.key(
        PrefKeys.library('books', 'filter'),
      );
      await open(tester, saved: {old: 'finished'});
      expect(find.byType(WorkTile), findsOneWidget);
      expect(
        find.byKey(const ValueKey('works-chip-state-finished')),
        findsOneWidget,
      );
    });

    testWidgets('the Catalogue has its own lenses', (tester) async {
      await open(
        tester,
        section: 'catalogue',
        works: [_w('Casablanca', kind: WorkKind.film, status: 'watching')],
      );
      expect(
        find.byKey(const ValueKey('works-lens-watchingNow')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('works-lens-audiobooks')), findsNothing);
      expect(find.byKey(const ValueKey('works-dock-kind')), findsOneWidget);
      expect(find.byKey(const ValueKey('works-dock-form')), findsNothing);
    });

    testWidgets('a work shows its state as a bar under the cover', (
      tester,
    ) async {
      await open(tester);
      expect(find.byType(WorkStatusBar), findsNWidgets(4));
    });
  });
}
