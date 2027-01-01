import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/era_bands.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/screens/works_view.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/widgets/alphabet_rail.dart';

// What a reader sees on a shelf and in its filters: the controls over the books, the letters beside them, the era bars
// and the chips. This knows what is drawn, where, and what a finger does to it.

// the app's own theme: its chips and cards are what is measured
final _theme = buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown));

int _n = 0;

Work _w(String title, {int? year = 2000}) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: '',
  year: year,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

final _shelfOf = [
  for (final c in 'ABCDEFGHIJKL'.split(''))
    for (var i = 1; i <= 3; i++) _w('$c title $i'),
];

void main() {
  Future<void> open(
    WidgetTester tester,
    List<Work> works, {
    Size size = const Size(360, 640),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: WorksView(
            works: works,
            onOpen: (_) {},
            sectionKey: 'books',
            prefs: prefs,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The pill a chip or a button draws, without the air a finger may press round it.
  Rect pill(WidgetTester tester, Finder of) => tester.getRect(
    find.descendant(of: of, matching: find.byType(Material)).first,
  );

  Finder key(String k) => find.byKey(ValueKey(k));

  testWidgets('the count and the arranging buttons share a line, and every '
      'control over the books is one height', (tester) async {
    await open(tester, _shelfOf);
    final count = tester.getCenter(key('works-count'));
    for (final k in [
      'works-sort',
      'works-group',
      'works-stack',
      'works-view',
    ]) {
      expect((tester.getCenter(key(k)).dy - count.dy).abs(), lessThan(2));
      expect(pill(tester, key(k)).height, 40, reason: k);
    }
    expect(tester.getSize(key('works-lens-readingNow')).height, 40);
    expect(pill(tester, key('works-filters')).height, 40);
  });

  testWidgets('the controls start on the same edge as the books', (
    tester,
  ) async {
    await open(tester, _shelfOf);
    final card = tester.getRect(
      find
          .descendant(
            of: find.byType(WorkTile).first,
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(tester.getRect(key('works-lens-readingNow')).left, card.left);
    expect(pill(tester, key('works-filters')).left, card.left);
    expect(tester.getRect(key('works-count')).left, card.left);
  });

  testWidgets(
    'a letter there is no room to print is a dot, and a finger on the '
    'strip still reaches it',
    (tester) async {
      await open(tester, _shelfOf, size: const Size(360, 360));
      final printed = [
        for (final c in 'ABCDEFGHIJKL'.split(''))
          if (key('rail-$c').evaluate().isNotEmpty) c,
      ];
      expect(printed.length, lessThan(12), reason: 'a short strip');
      expect(key('rail-gap'), findsWidgets);

      final rail = tester.getRect(key('alphabet-rail'));
      final finger = await tester.startGesture(rail.topCenter);
      final reached = <String>{};
      // down the whole strip and back up: a drag is only a drag once the finger has moved a little
      for (final y in [
        for (var y = rail.top; y < rail.bottom; y += 3) y,
        for (var y = rail.bottom; y > rail.top; y -= 3) y,
      ]) {
        await finger.moveTo(Offset(rail.center.dx, y));
        await tester.pump();
        for (final e
            in find
                .descendant(of: key('rail-bubble'), matching: find.byType(Text))
                .evaluate()) {
          reached.add((e.widget as Text).data!);
        }
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(reached, containsAll('ABCDEFGHIJKL'.split('')));
    },
  );

  testWidgets('the strip rises as the controls scroll away, and stays off the '
      "screen's edge", (tester) async {
    await open(tester, _shelfOf);
    final before = tester.getRect(key('alphabet-rail'));
    expect(before.right, lessThanOrEqualTo(356));
    await tester.drag(find.text('A title 1'), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(key('alphabet-rail')).height,
      greaterThan(before.height + 80),
    );
  });

  testWidgets(
    '# is on the strip where those titles are in the list: digits and '
    'marks at the head, other scripts at the foot',
    (tester) async {
      await open(tester, [
        ..._shelfOf,
        _w('1984'),
        _w('বাংলা বই'),
      ], size: const Size(800, 1600));
      final a = tester.getCenter(key('rail-A')).dy;
      final l = tester.getCenter(key('rail-L')).dy;
      expect(tester.getCenter(key('rail-#')).dy, lessThan(a));
      expect(tester.getCenter(key('rail-#end')).dy, greaterThan(l));
    },
  );

  testWidgets('a title that opens with a mark is listed under its letter, as '
      'the strip files it', (tester) async {
    await open(tester, [
      _w('Cesar'),
      _w('"Beta"'),
      _w('<i>Delta'),
      _w('Alpha'),
      _w('Éclair'),
      _w('Fig'),
    ], size: const Size(800, 1600));
    final ys = [
      for (final t in ['Alpha', '"Beta"', 'Cesar', 'Éclair', 'Fig', '<i>Delta'])
        tester.getTopLeft(find.text(t).first).dy,
    ];
    expect(ys, [...ys]..sort(), reason: 'A, B, C, E, F, then I of <i>');
    expect(railLetter('"Beta"'), 'B');
  });

  for (final scale in [1.0, 1.5]) {
    testWidgets('the era bars stand on one line, and their names are one size '
        'and whole, at $scale text', (tester) async {
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final works = [
        for (final y in [-350, 800, 1600, 1850, 1925, 1935, 1945, 2010, 2050])
          _w('Book of $y', year: y),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWorkFilterSheet(
                  context,
                  works: works,
                  sets: const WorkFormSets(),
                  filters: WorkFilters.none,
                  catalogue: false,
                  onChanged: (_) {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final sizes = <double>{};
      final feet = <double>{};
      for (final band in eraBands([for (final w in works) w.year])) {
        final bar = key('filter-era-${band.key}');
        final name = tester.renderObject<RenderParagraph>(
          find.descendant(of: bar, matching: find.byType(RichText)).last,
        );
        sizes.add(name.textScaler.scale(name.text.style!.fontSize!));
        expect(
          name.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(name.size.width + 0.01),
          reason: 'a word of ${name.text.toPlainText()} is cut',
        );
        feet.add(
          tester
              .getRect(
                find.descendant(of: bar, matching: find.byType(DecoratedBox)),
              )
              .bottom,
        );
      }
      expect(sizes, hasLength(1));
      expect(sizes.single, greaterThanOrEqualTo(11 * scale));
      expect(feet, hasLength(1));
    });
  }

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 1.5),
    (const Size(360, 640), 2.0),
    (const Size(412, 860), 1.5),
    (const Size(412, 860), 2.0),
  ]) {
    testWidgets('the arranging buttons stand apart at $scale text, '
        '${size.width} wide', (tester) async {
      await open(tester, _shelfOf, size: size, text: scale);

      void look(String when) {
        final buttons = [
          for (final k in [
            'works-sort',
            'works-group',
            'works-stack',
            'works-view',
          ])
            pill(tester, key(k)),
        ];
        for (var i = 1; i < buttons.length; i++) {
          expect(
            buttons[i].left - buttons[i - 1].right,
            greaterThanOrEqualTo(4),
            reason: '$when: $i',
          );
        }
        expect(buttons.last.right, lessThanOrEqualTo(size.width), reason: when);
        final count = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: key('works-count'),
            matching: find.byType(RichText),
          ),
        );
        expect(
          count.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(count.size.width + 0.01),
          reason: '$when: a word of the count is broken',
        );
        final said = tester.getRect(key('works-count'));
        for (final b in buttons) {
          expect(b.overlaps(said), isFalse, reason: when);
        }
        expect(tester.takeException(), isNull, reason: when);
      }

      look('every book');
      await tester.tap(key('works-lens-readingNow'));
      await tester.pumpAndSettle();
      expect(find.textContaining(' of '), findsOneWidget);
      look('filtered');
    });
  }

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('the number on a filter button is inside its disc at $scale '
        'text', (tester) async {
      await open(tester, _shelfOf, size: const Size(412, 860), text: scale);
      await tester.tap(key('works-lens-readingNow'));
      await tester.pumpAndSettle();
      final badges = key('dock-badge');
      expect(badges, findsWidgets);
      for (var i = 0; i < badges.evaluate().length; i++) {
        final disc = tester.getRect(badges.at(i));
        final digits = find.descendant(
          of: badges.at(i),
          matching: find.byType(RichText),
        );
        final number = tester.renderObject<RenderParagraph>(digits);
        // the height the number needs, which a shorter disc would squash it out of
        expect(
          number.getMaxIntrinsicHeight(double.infinity),
          lessThanOrEqualTo(disc.height),
        );
        final drawn = tester.getRect(digits);
        expect(drawn.top, greaterThanOrEqualTo(disc.top));
        expect(drawn.bottom, lessThanOrEqualTo(disc.bottom));
        expect((drawn.center.dy - disc.center.dy).abs(), lessThan(1));
        expect(disc.width, greaterThanOrEqualTo(disc.height - 0.01));
      }
    });
  }

  testWidgets('wrapped chips are as far apart down as across', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showWorkFilterSheet(
                context,
                works: _shelfOf,
                sets: const WorkFormSets(),
                filters: WorkFilters.none,
                catalogue: false,
                onChanged: (_) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final pills = [
      for (final s in [
        'active',
        'paused',
        'notStarted',
        'finished',
        'abandoned',
      ])
        pill(tester, key('filter-state-$s')),
    ];
    final rows = {for (final r in pills) r.top}.toList()..sort();
    expect(rows.length, greaterThan(1), reason: 'the chips wrap');
    for (var i = 1; i < rows.length; i++) {
      final above = pills.firstWhere((r) => r.top == rows[i - 1]);
      expect(rows[i] - above.bottom, 8);
    }
  });
}
