import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/top_bar.dart';

import '../support/fake_anthologies.dart';
import '../support/memory_library.dart';

// THE TOP OF A PAGE IS ONE SURFACE (ADR-0121): the boards' name and the search every board shares float together (on
// Quotes the filters leave with the list, ADR-0171), the search stays put while the boards are swiped and searches
// whichever board is showing, the Anthologies board has it too, and a bar's back button, title and actions are one
// surface rather than three.
//
// This knows the screen (the words, the hints, where things are drawn, what a press at a point lands on) and, beyond
// it, three things nothing on the screen can name: a list's viewport in a hit test (to ask whether a press at a point
// reaches the page or the top), and, for the last test, `UnderTopBar` and the pixels of a picture of it, because how
// far a page fades out under its top is a gradient of alpha that only a picture shows.

void main() {
  late MemoryLibrary lib;
  late FakeAnthologies anthologies;

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    t.view.viewPadding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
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
          anthologies: anthologies,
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

  setUp(() async {
    lib = MemoryLibrary();
    anthologies = FakeAnthologies();
    for (var i = 1; i <= 30; i++) {
      await lib.addWork(WorkDraft(title: 'Book $i'));
    }
    await lib.addWork(
      const WorkDraft(title: 'Casablanca', kind: WorkKind.film),
    );
    await lib.addWork(const WorkDraft(title: 'Dark', kind: WorkKind.show));
    for (var i = 1; i <= 30; i++) {
      await lib.addQuote(QuoteDraft(text: 'Line number $i on its own.'));
    }
    await anthologies.create('Sea poems', '');
    await anthologies.create('Winter evenings', '');
  });

  /// Moves to the next board with its arrow.
  Future<void> next(WidgetTester t) async {
    await t.tap(find.byTooltip('Next board'));
    await t.pumpAndSettle();
  }

  /// The search box, found by the hint it shows while empty.
  Finder box(String hint) =>
      find.ancestor(of: find.text(hint), matching: find.byType(TextField));

  /// Whether a press at [p] reaches the page's list rather than the top over it.
  bool reachesPage(WidgetTester t, Offset p) {
    final result = HitTestResult();
    t.binding.hitTestInView(result, p, t.view.viewId);
    return result.path
        .map((e) => e.target)
        .whereType<RenderViewport>()
        .any((v) => v.axisDirection == AxisDirection.down);
  }

  /// A picture of the whole screen: the colour at a point, as 0xRRGGBBAA.
  Future<int Function(int x, int y)> shot(WidgetTester t) async {
    final view = t.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final size = t.view.physicalSize;
    final bytes = (await t.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!;
    }))!;
    return (x, y) => bytes.getUint32((y * size.width.toInt() + x) * 4);
  }

  testWidgets(
    'the Anthologies board has the search the other boards have, and it finds anthologies by name',
    (t) async {
      await open(t);
      for (var i = 0; i < 3; i++) {
        await next(t);
      }
      expect(find.text('Winter evenings'), findsOneWidget);
      await t.enterText(box('Search anthologies by name'), 'sea');
      await t.pumpAndSettle();
      expect(find.text('Sea poems'), findsOneWidget);
      expect(find.text('Winter evenings'), findsNothing);
    },
  );

  testWidgets(
    'the search stays put as the boards are swiped, and searches the board that comes',
    (t) async {
      await open(t);
      await t.enterText(box('Title or creator'), 'Casablanca');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      final before = t.getRect(find.text('Casablanca').first);
      // a swipe across the shelf, below the top
      await t.flingFrom(const Offset(300, 500), const Offset(-300, 0), 1500);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.text('Catalogue'), findsOneWidget);
      // the same words in the same box, where it was
      final typed = find.descendant(
        of: find.byType(TextField),
        matching: find.text('Casablanca'),
      );
      expect(typed, findsOneWidget);
      expect(t.getRect(typed), before);
      // and the Catalogue was searched by them
      expect(find.text('Casablanca'), findsNWidgets(2));
      expect(find.text('Dark'), findsNothing);
    },
  );

  testWidgets('on Quotes the name and the search are one surface: no quote can be pressed between them, and scrolling '
      'moves neither; the filters leave with the quotes', (t) async {
    await open(t);
    await next(t);
    await next(t);
    final favourites = t.getRect(find.text('Favourites'));
    final search = t.getRect(find.text('Search words and names'));
    await t.dragFrom(const Offset(200, 600), const Offset(0, -400));
    await t.pumpAndSettle();
    expect(find.text('Favourites').hitTestable(), findsNothing);
    expect(favourites.top, greaterThan(search.bottom));
    expect(t.getRect(find.text('Search words and names')), search);
    // the quotes now run under the top; from the board's name to the foot of the search, across the width less
    // the surface's round ends, every press lands on the top
    final name = t.getRect(find.text('Quotes').first);
    final width = t.view.physicalSize.width;
    for (var y = name.top; y <= search.bottom; y += 4) {
      for (var x = 40.0; x <= width - 40; x += 12) {
        expect(
          reachesPage(t, Offset(x, y)),
          isFalse,
          reason: 'a press at ($x, $y) reaches the quotes under the top',
        );
      }
    }
  });

  testWidgets(
    'a settings page: its back button, title and actions stand on one surface, not on three with the page between',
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
      final back = t.getRect(find.byTooltip('Back'));
      final title = t.getRect(find.text('Look & language').last);
      final picture = await shot(t);
      // the ground just past the back button is the ground just before the title, and just after it
      final y = back.center.dy.round();
      final ground = picture(title.left.round() - 3, y);
      expect(picture(back.right.round() + 2, y), ground);
      expect(picture(title.right.round() + 6, y), ground);
    },
  );

  testWidgets(
    'a page fades out under its top as it does under the tabs: gone above the foot, half at it, whole below it',
    (t) async {
      t.view.physicalSize = const Size(200, 400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const foot = 100.0;
      final shot = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: shot,
            child: const ColoredBox(
              color: Colors.white,
              child: UnderTopBar(
                bar: SizedBox(height: foot),
                child: ColoredBox(
                  color: Color(0xFFFF0000),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final boundary =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = (await t.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      }))!;
      // how much of the red page shows at a height: the shadow over it darkens every channel alike, so the page's
      // share is how far green falls short of red
      double page(int y) {
        final i = (y * 200 + 100) * 4;
        final r = bytes.getUint8(i), g = bytes.getUint8(i + 1);
        return r == 0 ? 0 : 1 - g / r;
      }

      expect(page(foot.toInt() - 20), lessThan(.05));
      expect(page(foot.toInt()), closeTo(.5, .1));
      expect(page(foot.toInt() + 20), greaterThan(.95));
    },
  );
}
