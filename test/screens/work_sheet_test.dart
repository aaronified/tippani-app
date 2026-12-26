import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_read_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart' show NoPicker;

/// The work's page as the sheet a reader opens it in (issue #322): its chrome, what it says and how often, and that
/// its controls can be pressed.
void main() {
  const scheme = ColorScheme.light(
    primaryContainer: Color(0xFFFF9C7A),
    surface: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF4F0EE),
  );

  Future<void> open(
    WidgetTester tester,
    MemoryLibrary lib,
    Work w, {
    Size size = const Size(412, 2400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(scheme),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showWorkSheet<void>(
                  context,
                  store: lib,
                  workId: w.id,
                  picker: NoPicker(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<(MemoryLibrary, Work)> seed({
    String title = 'Walden',
    WorkKind kind = WorkKind.book,
    String status = '',
    List<String> genres = const [],
    int quotes = 2,
    String location = '999',
  }) async {
    final lib = MemoryLibrary();
    final w = await lib.addWork(
      WorkDraft(title: title, creator: 'Thoreau', kind: kind),
    );
    await lib.setWorkDetails(w.id, WorkDetails(status: status, genres: genres));
    for (var i = 0; i < quotes; i++) {
      await lib.addQuote(
        QuoteDraft(
          text: 'Line $i.',
          workId: w.id,
          chapter: 'Chapter $i',
          location: location,
          favorite: i == 0,
        ),
      );
    }
    return (lib, w);
  }

  group('a very long title', () {
    final long = '${'A very long title indeed. ' * 12}The end of it.';

    for (final scale in [1.5, 2.0]) {
      testWidgets('leaves room for the page on a small phone at text $scale, '
          'and can be read to its end', (tester) async {
        final (lib, w) = await seed(title: long);
        await open(
          tester,
          lib,
          w,
          size: const Size(360, 640),
          textScale: scale,
        );
        // an overflowing header fails the test here by itself
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(ListView)).height,
          greaterThan(200),
          reason: 'the page under the header keeps its share of the sheet',
        );
        final title = find.text(long);
        final window = find.ancestor(
          of: title,
          matching: find.byType(SingleChildScrollView),
        );
        await tester.drag(window, const Offset(0, -4000));
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(title).dy,
          lessThanOrEqualTo(tester.getBottomLeft(window).dy + 1),
          reason: 'the last line of the title is on screen',
        );
      });
    }
  });

  group('the sheet', () {
    testWidgets('has the rounded corners and the handle of every other sheet', (
      tester,
    ) async {
      final (lib, w) = await seed();
      await open(tester, lib, w);
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).clipBehavior,
        Clip.antiAlias,
        reason: 'the header may not paint over the corners',
      );
      final grip = find.byKey(const ValueKey('sheet-grip'));
      expect(tester.getSize(grip), const Size(32, 4));
      expect(
        (tester.widget<Container>(grip).decoration! as BoxDecoration).color,
        scheme.onSurfaceVariant,
      );
      // where the Material handle's middle is, on the other sheets
      expect(
        tester.getCenter(grip).dy -
            tester.getTopLeft(find.byType(BottomSheet)).dy,
        24,
      );
    });

    testWidgets('has no hard edge where the header ends', (tester) async {
      final (lib, w) = await seed();
      await open(tester, lib, w);
      final top = tester.getTopLeft(find.byType(BottomSheet)).dy.round();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(BottomSheet),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      late List<int> greens;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        // a column left of everything drawn: the header's ground, then the page's
        greens = [
          for (var y = top + 30; y < top + 160; y++)
            data.getUint8((y * image.width + 6) * 4 + 1),
        ];
        image.dispose();
      });
      expect(
        greens.first,
        isNot(greens.last),
        reason: 'the header is still tinted (ADR-0066)',
      );
      for (var i = 1; i < greens.length; i++) {
        expect((greens[i] - greens[i - 1]).abs(), lessThanOrEqualTo(3));
      }
    });
  });

  testWidgets('the delete button is the last thing on the page', (
    tester,
  ) async {
    final (lib, w) = await seed(quotes: 3);
    await open(tester, lib, w);
    final delete = tester.getTopLeft(find.byKey(const ValueKey('work-delete')));
    expect(
      delete.dy,
      greaterThan(tester.getBottomLeft(find.text('Line 2.')).dy),
    );
  });

  testWidgets('the number of quotes is said once, and favourites once', (
    tester,
  ) async {
    final (lib, w) = await seed();
    await open(tester, lib, w);
    expect(find.textContaining('2 quotes'), findsOneWidget);
    expect(find.text('2'), findsNothing, reason: 'no bare count on a tile');
    expect(find.textContaining('favourite'), findsOneWidget);
    expect(find.text('2 chapters'), findsOneWidget);
  });

  testWidgets('a favourite is a heart, on the card and on the filter', (
    tester,
  ) async {
    final (lib, w) = await seed();
    await open(tester, lib, w);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('work-favourites')),
        matching: find.byIcon(Ti.heart),
      ),
      findsOneWidget,
    );
    // one on the favourite quote's card; the empty stars left on the page are the rating's
    expect(find.byIcon(Ti.heartFilled), findsOneWidget);
    expect(find.byIcon(Ti.starFilled), findsNothing);
  });

  testWidgets('the empty detail fields are folded behind one row', (
    tester,
  ) async {
    final (lib, w) = await seed(quotes: 0);
    await open(tester, lib, w);
    final year = find.byKey(const ValueKey('work-year'));
    expect(find.byKey(const ValueKey('work-title')), findsOneWidget);
    expect(year, findsNothing);
    expect(find.text('not said'), findsOneWidget, reason: 'the description');
    await tester.tap(find.text('Show empty fields'));
    await tester.pumpAndSettle();
    expect(year, findsOneWidget);
    expect(find.byKey(const ValueKey('work-isbn')), findsOneWidget);
    await tester.tap(find.text('Hide empty fields'));
    await tester.pumpAndSettle();
    expect(year, findsNothing);
  });

  testWidgets('a long list of genres goes under its label, as a long title '
      'does', (tester) async {
    final (lib, w) = await seed(
      genres: [for (var i = 0; i < 8; i++) 'Genre number $i'],
    );
    await open(tester, lib, w);
    final row = find.byKey(const ValueKey('work-genres'));
    final label = find.descendant(of: row, matching: find.text('Genres'));
    final value = find.descendant(
      of: row,
      matching: find.textContaining('Genre number 0'),
    );
    expect(tester.getTopLeft(value).dx, tester.getTopLeft(label).dx);
    expect(
      tester.getTopLeft(value).dy,
      greaterThan(tester.getBottomLeft(label).dy),
    );
  });

  testWidgets('the sort and group chips are one height and say what they do', (
    tester,
  ) async {
    final (lib, w) = await seed();
    await open(tester, lib, w);
    expect(find.text('Sort: Position'), findsOneWidget);
    expect(find.text('Group: Chapter'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('work-sort-chip'))).height,
      tester.getSize(find.byKey(const ValueKey('work-group-chip'))).height,
    );
  });

  testWidgets('the group chip goes under the sort chip where the two do not '
      'fit side by side', (tester) async {
    final (lib, w) = await seed();
    await open(tester, lib, w, size: const Size(360, 2400), textScale: 1.5);
    final sort = tester.getRect(find.byKey(const ValueKey('work-sort-chip')));
    final group = tester.getRect(find.byKey(const ValueKey('work-group-chip')));
    expect(group.right, lessThanOrEqualTo(360 - 16));
    expect(group.top, greaterThan(sort.bottom));
  });

  testWidgets('the status chip is as tall as the format tiles and takes a '
      'thumb', (tester) async {
    final (lib, w) = await seed(status: 'paused');
    await open(tester, lib, w);
    final pill = find.byKey(const ValueKey('shelf-button'));
    final tile = find.byTooltip('2 quotes · Offline');
    expect(tester.getSize(pill).height, tester.getSize(tile).height);
    // 4 above the chip is still the chip's to press
    await tester.tapAt(tester.getRect(pill).topCenter - const Offset(0, 4));
    await tester.pumpAndSettle();
    // the sheet that opened shows where the reader is, and says nothing of a server this phone does not have
    expect(find.text('Status · Paused'), findsOneWidget);
    expect(find.textContaining('server'), findsNothing);
  });

  testWidgets('a status the app has no word for still reads as words', (
    tester,
  ) async {
    final (lib, w) = await seed(status: 'want-to-read-later');
    await open(tester, lib, w);
    expect(find.text('Want to read later'), findsOneWidget);
    expect(find.textContaining('want-to'), findsNothing);
  });

  group('a position under a quote', () {
    Future<void> read(
      WidgetTester tester,
      String location, {
      WorkKind kind = WorkKind.book,
    }) async {
      final (lib, w) = await seed(quotes: 1, kind: kind, location: location);
      final quotes = await lib.quotes(workId: w.id);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkReadScreen(work: w, quotes: quotes),
        ),
      );
    }

    for (final (typed, shown) in [
      ('999', 'p. 999'),
      ('1,024', 'p. 1,024'),
      ('12-14', 'p. 12-14'),
      ('xii', 'p. xii'),
      // what already says what it is, is left as typed
      ('p. 157', 'p. 157'),
      ('loc. 2041', 'loc. 2041'),
      ('mild', 'mild'),
    ]) {
      testWidgets('a book\'s "$typed" reads "$shown"', (tester) async {
        await read(tester, typed);
        expect(find.text(shown), findsOneWidget);
      });
    }

    testWidgets('a number on a film is not a page', (tester) async {
      await read(tester, '42', kind: WorkKind.film);
      expect(find.text('42'), findsOneWidget);
    });
  });
}
