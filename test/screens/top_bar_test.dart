import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/elevation.dart';
import 'package:tippani/widgets/floating_button.dart';

import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

// THE TOP OF A PAGE FLOATS (ADR-0119, after Lexodle's): the bar has no background, the page runs under its controls,
// the first row starts clear of them, and nothing scrolls up behind the clock.
//
// This knows the screen (what is drawn, where, the words on it) and, beyond it, three things nothing on the screen
// can show a test: which `Scrollable` is the page's own list (to measure where the page begins), what a press at a
// point lands on (`hitTestInView`, to ask what is behind the clock), and the `Elevation` table (a shadow is a few
// per cent of black, which no widget test can see in a picture).

void main() {
  late MemoryLibrary lib;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
    for (var i = 1; i <= 30; i++) {
      await lib.addWork(WorkDraft(title: 'Book $i'));
    }
  });

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    // a phone's status bar and gesture bar
    t.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    t.view.viewPadding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(t.view.reset);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          quiz: FakeQuiz(),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await t.pumpAndSettle();
  }

  /// Where the page's own list begins: the tallest list that scrolls down the screen.
  Rect page(WidgetTester t) {
    final lists =
        find
            .byType(Scrollable)
            .evaluate()
            .where(
              (e) =>
                  (e.widget as Scrollable).axisDirection == AxisDirection.down,
            )
            .map((e) => t.getRect(find.byWidget(e.widget)))
            .toList()
          ..sort((a, b) => b.height.compareTo(a.height));
    return lists.first;
  }

  /// The foot of the shelf's floating top: its search field.
  double barFoot(WidgetTester t) =>
      t.getRect(find.text('Title or creator')).bottom;

  testWidgets(
    'the shelf at rest: the first book starts below the search, not under it',
    (t) async {
      await open(t);
      final first = t.getRect(
        find
            .ancestor(of: find.text('Book 1'), matching: find.byType(Card))
            .first,
      );
      expect(first.top, greaterThan(barFoot(t)));
    },
  );

  testWidgets(
    'the shelf runs up under its floating top, so the books pass behind the search as they scroll',
    (t) async {
      await open(t);
      // the list reaches the foot of the status bar, well above the search that floats over it
      expect(page(t).top, lessThan(t.getRect(find.text('Library')).top));
      await t.dragFrom(const Offset(200, 600), const Offset(0, -300));
      await t.pumpAndSettle();
      final passing = List.generate(30, (i) => 'Book ${i + 1}').where((name) {
        final f = find.text(name);
        if (f.evaluate().isEmpty) return false;
        final r = t.getRect(f.first);
        return r.top < barFoot(t) && r.bottom > 32;
      });
      expect(passing, isNotEmpty);
    },
  );

  testWidgets('scrolled, nothing on the shelf is behind the clock', (t) async {
    await open(t);
    // scroll in small steps until a book's title has been carried up across the status bar's strip
    Rect? crossing;
    for (var i = 0; i < 80 && crossing == null; i++) {
      await t.dragFrom(const Offset(200, 600), const Offset(0, -32));
      await t.pumpAndSettle();
      for (var n = 1; n <= 30 && crossing == null; n++) {
        final f = find.text('Book $n');
        if (f.evaluate().isEmpty) continue;
        final r = t.getRect(f.first);
        if (r.top < 14 && r.bottom > 18) crossing = r;
      }
    }
    expect(crossing, isNotNull, reason: 'no title ever crossed the strip');
    // a press on that title, in the strip, reaches nothing the shelf drew: it is not drawn there
    final result = HitTestResult();
    t.binding.hitTestInView(
      result,
      Offset(crossing!.center.dx, 16),
      t.view.viewId,
    );
    final words = result.path
        .map((e) => e.target)
        .whereType<RenderParagraph>()
        .map((p) => p.text.toPlainText());
    expect(words.where((w) => w.startsWith('Book ')), isEmpty);
  });

  testWidgets('Add a book stands on the floating shadow', (t) async {
    await open(t);
    final shadows = find
        .descendant(
          of: find.ancestor(
            of: find.byTooltip('Add a book'),
            matching: find.byType(FloatingButton),
          ),
          matching: find.byType(DecoratedBox),
        )
        .evaluate()
        .map((e) => (e.widget as DecoratedBox).decoration)
        .map(
          (d) => d is ShapeDecoration
              ? d.shadows
              : d is BoxDecoration
              ? d.boxShadow
              : null,
        )
        .whereType<List<BoxShadow>>();
    expect(
      shadows,
      anyElement(
        orderedEquals(Elevation.boxShadows(Lift.floating, Brightness.light)),
      ),
    );
  });

  testWidgets(
    'a settings page: its title floats over the page and the first row starts below it',
    (t) async {
      await open(t);
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Look & language'));
      await t.pumpAndSettle();
      await t.tap(find.text('Look & language'));
      await t.pumpAndSettle();
      final title = t.getRect(find.text('Look & language').last);
      expect(page(t).top, lessThan(title.top));
      final rows = find.descendant(
        of: find.byType(ListView).last,
        matching: find.byType(ListTile),
      );
      expect(t.getRect(rows.first).top, greaterThan(title.bottom));
    },
  );
}
