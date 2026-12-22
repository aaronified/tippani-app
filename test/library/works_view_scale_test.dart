// A shelf of ten thousand works, on a phone-sized screen: what is built, and what a press costs.
//
// This file knows the widget types a row and a cover are drawn with (`WorkTile`, `WorkCover`) and the keys the covers
// already carry for the other tests (`cover-<id>`), because "how many of them exist" is the thing measured and nothing
// on the screen says it: a reader sees the same twelve rows whether ten thousand more were built below them or not.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/works_view.dart';

List<Work> _shelf(int n, {int Function(int i)? yearOf}) => [
  for (var i = 1; i <= n; i++)
    Work(
      id: i,
      kind: WorkKind.book,
      // titles out of order, so sorting has work to do
      title: 'Book ${(i * 7919) % n}',
      creator: 'Author ${i % 97}',
      year: yearOf?.call(i) ?? 1900 + i % 120,
      language: 'en',
      createdAt: DateTime.utc(2020).add(Duration(minutes: i)),
      updatedAt: DateTime.utc(2026),
      cover: '${i.toRadixString(16).padLeft(16, '0')}.png',
    ),
];

/// Answers every cover with nothing, and counts the asks: one per cover that was built.
class _CountingSource extends CoverSource {
  final asked = <String>{};

  @override
  Future<File?> fileFor(String name) async {
    asked.add(name);
    return null;
  }

  @override
  Future<String?> upload(Work work, _, _) async => null;
}

Future<SharedPreferences> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

Widget _app(
  List<Work> works,
  SharedPreferences prefs, {
  Set<int> selected = const {},
  CoverSource? covers,
}) => MaterialApp(
  home: CoverScope(
    source: covers,
    child: Scaffold(
      body: WorksView(
        works: works,
        onOpen: (_) {},
        onLongPress: (_) {},
        selected: selected,
        sectionKey: 'books',
        prefs: prefs,
      ),
    ),
  ),
);

int _built(Finder f) => f.evaluate().length;

/// Presses a toolbar control the way a thumb does on a narrow phone: the row slides sideways to it first.
Future<void> _press(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  final shelf = _shelf(10000);

  testWidgets('a list of ten thousand works builds a screenful of rows', (
    tester,
  ) async {
    final prefs = await _phone(tester);
    await tester.pumpWidget(_app(shelf, prefs));
    await tester.pumpAndSettle();
    expect(find.text('10,000 works'), findsOneWidget);
    final rows = _built(find.byType(WorkTile, skipOffstage: false));
    expect(rows, greaterThan(3));
    expect(rows, lessThan(40), reason: 'a screen holds about a dozen rows');

    // further down the shelf is still there, and the rows behind are let go
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(WorkTile), findsWidgets);
    expect(
      _built(find.byType(WorkTile, skipOffstage: false)),
      lessThan(40),
      reason: 'scrolled-past rows are not kept',
    );
  });

  testWidgets('the wall of covers builds only the covers on the screen', (
    tester,
  ) async {
    final prefs = await _phone(tester);
    final covers = _CountingSource();
    await tester.pumpWidget(_app(shelf, prefs, covers: covers));
    await tester.pumpAndSettle();
    await _press(tester, 'works-view');
    await tester.pumpAndSettle();

    final cells = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('cover-'),
      skipOffstage: false,
    );
    expect(_built(cells), greaterThan(3));
    expect(_built(cells), lessThan(60), reason: 'a screen of covers, 3 across');
    expect(
      covers.asked.length,
      lessThan(60),
      reason:
          'and only those are asked for: a wall of ten thousand is not '
          'ten thousand downloads',
    );

    // scrolling far down brings later covers in
    final first = find.byKey(const ValueKey('cover-1'), skipOffstage: false);
    final firstShown = first.evaluate().isNotEmpty;
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(_built(cells), greaterThan(3));
    expect(_built(cells), lessThan(60));
    if (firstShown) expect(first, findsNothing);
  });

  testWidgets('a group of the wall folds and opens, and its covers come back', (
    tester,
  ) async {
    final prefs = await _phone(tester);
    // years 1901 to 1912: the 1910s are the first group, newest first
    final few = _shelf(12, yearOf: (i) => 1900 + i);
    await tester.pumpWidget(_app(few, prefs));
    await tester.pumpAndSettle();
    await _press(tester, 'works-view');
    await _press(tester, 'works-group');
    await tester.tap(find.text('Decade').last);
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('works-group-1910s'));
    final tenth = find.byKey(const ValueKey('cover-10'));
    expect(tenth, findsOneWidget);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(tenth, findsNothing);
    expect(find.byKey(const ValueKey('cover-9')), findsOneWidget);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(tenth, findsOneWidget);
  });

  testWidgets(
    'picking a work rebuilds its own row, not every row on the screen',
    (tester) async {
      final prefs = await _phone(tester);
      final picked = <int>{shelf.last.id};
      await tester.pumpWidget(_app(shelf, prefs, selected: picked));
      await tester.pumpAndSettle();
      final shown = tester.widgetList<WorkTile>(find.byType(WorkTile)).toList();
      // the lenses and the filter dock take room above the rows, so fewer are in view than before
      expect(shown.length, greaterThan(3));
      var rebuilt = <String>[];
      debugOnRebuildDirtyWidget = (e, _) {
        if (e.widget case final WorkTile t) rebuilt.add(t.work.title);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      // the library screen changes its own set in place and builds again
      picked.add(shown[2].work.id);
      await tester.pumpWidget(_app(shelf, prefs, selected: picked));
      expect(rebuilt, [shown[2].work.title]);
      expect(
        tester
            .widgetList<WorkTile>(find.byType(WorkTile))
            .where((t) => t.work.id == shown[2].work.id)
            .single
            .selected,
        isTrue,
        reason: 'and it is drawn picked',
      );
      rebuilt = [];
      picked.remove(shown[2].work.id);
      await tester.pumpWidget(_app(shelf, prefs, selected: picked));
      expect(rebuilt, [shown[2].work.title]);
    },
  );

  testWidgets(
    'picking one more work does not sort the shelf again: it costs a fraction of a re-sort',
    (tester) async {
      final prefs = await _phone(tester);
      // big enough that sorting, not drawing a screenful, is what a re-sort costs here
      final big = _shelf(50000);
      final picked = <int>{big.first.id};
      var current = big;
      await tester.pumpWidget(_app(current, prefs, selected: picked));
      await tester.pumpAndSettle();

      // A toggle is the parent rebuilding with its own set changed in place, as the library screen does.
      Future<Duration> toggle() async {
        picked.add(big[picked.length].id);
        final s = Stopwatch()..start();
        await tester.pumpWidget(_app(current, prefs, selected: picked));
        return s.elapsed;
      }

      // A new list from the parent (a reload) has to be filtered, sorted and grouped again.
      Future<Duration> reload() async {
        current = [...big];
        final s = Stopwatch()..start();
        await tester.pumpWidget(_app(current, prefs, selected: picked));
        return s.elapsed;
      }

      // warm up both paths, then take the best of several runs of each so a busy machine does not decide it
      for (var i = 0; i < 3; i++) {
        await toggle();
        await reload();
      }
      var bestToggle = const Duration(days: 1), bestResort = bestToggle;
      for (var i = 0; i < 6; i++) {
        final t = await toggle(), r = await reload();
        if (t < bestToggle) bestToggle = t;
        if (r < bestResort) bestResort = r;
      }
      expect(
        bestToggle.inMicroseconds,
        lessThan(bestResort.inMicroseconds / 3),
        reason:
            'a pick took ${bestToggle.inMilliseconds} ms and a re-sort '
            '${bestResort.inMilliseconds} ms: a pick must not sort the shelf',
      );
    },
  );
}
