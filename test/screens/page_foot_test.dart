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

import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

// A reader scrolls a page to its end: the last row comes to rest above the add button and the tabs, so its own
// buttons can be pressed. This knows the screen: what is drawn, where, and the words on it.

void main() {
  late MemoryLibrary lib;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
  });

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    // a phone's gesture bar
    t.view.padding = const FakeViewPadding(bottom: 24);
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
  }

  Future<void> scrollToEnd(WidgetTester t) async {
    // a thumb on the middle of the page, pushing it up until it stops
    for (var i = 0; i < 40; i++) {
      await t.dragFrom(const Offset(120, 560), const Offset(0, -400));
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  /// The top of whatever floats over the foot of the page: the add button, else the tabs.
  double floatingTop(WidgetTester t) {
    final button = find.byType(FloatingActionButton).hitTestable();
    final tabs = t.getRect(find.byType(NavigationBar)).top;
    return button.evaluate().isEmpty
        ? tabs
        : t.getRect(button.first).top.clamp(0, tabs).toDouble();
  }

  testWidgets(
    'Home scrolled to its end: the last favourite\'s buttons are clear of Add a quote',
    (t) async {
      final walden = await lib.addWork(const WorkDraft(title: 'Walden'));
      for (var i = 0; i < 4; i++) {
        await lib.addQuote(
          QuoteDraft(text: 'Kept number $i', workId: walden.id, favorite: true),
        );
      }
      await open(t);
      await scrollToEnd(t);
      final last = find.text('Kept number 0').evaluate().isNotEmpty
          ? 'Kept number 0'
          : 'Kept number 3';
      final card = t.getRect(
        find
            .ancestor(of: find.text(last).last, matching: find.byType(Card))
            .first,
      );
      expect(card.bottom, lessThanOrEqualTo(floatingTop(t)));
    },
  );

  testWidgets(
    'the library scrolled to its end: the last book rests above Add a book and the tabs',
    (t) async {
      for (var i = 1; i <= 30; i++) {
        await lib.addWork(WorkDraft(title: 'Book $i'));
      }
      await open(t);
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Boards'),
        ),
      );
      await t.pumpAndSettle();
      await scrollToEnd(t);
      final last = t.getRect(
        find
            .ancestor(of: find.text('Book 30'), matching: find.byType(Card))
            .first,
      );
      expect(last.bottom, lessThanOrEqualTo(floatingTop(t)));
    },
  );

  testWidgets(
    'scrolling the shelf changes nothing under the tabs or beside them: no row shows through the gaps',
    (t) async {
      for (var i = 1; i <= 30; i++) {
        await lib.addWork(WorkDraft(title: 'Book $i'));
      }
      await open(t);
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Boards'),
        ),
      );
      await t.pumpAndSettle();
      final bar = t.getRect(find.byType(NavigationBar));
      final screen = t.view.physicalSize / t.view.devicePixelRatio;
      // the strip under the floating tabs and the margins either side of them, the bar itself left out
      final gaps = [
        Rect.fromLTRB(0, bar.bottom + 1, screen.width, screen.height),
        Rect.fromLTRB(0, bar.top, bar.left - 1, bar.bottom),
        Rect.fromLTRB(bar.right + 1, bar.top, screen.width, bar.bottom),
      ];
      Future<List<int>> gapsNow() async {
        var shot = t.renderObject(find.byType(Scaffold).first);
        while (shot is! RenderRepaintBoundary || shot.size != screen) {
          shot = shot.parent!;
        }
        final boundary = shot;
        final (width, bytes) = (await t.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return (image.width, data!);
        }))!;
        return [
          for (final r in gaps)
            for (var y = r.top.ceil(); y < r.bottom.floor(); y++)
              for (var x = r.left.ceil(); x < r.right.floor(); x++)
                bytes.getUint32((y * width + x) * 4),
        ];
      }

      final before = await gapsNow();
      // rows pass under the bar as the reader scrolls; what is around the bar should not move with them
      await t.dragFrom(const Offset(120, 560), const Offset(0, -137));
      await t.pumpAndSettle();
      final after = await gapsNow();
      var changed = 0;
      for (var i = 0; i < before.length; i++) {
        if (before[i] != after[i]) changed++;
      }
      expect(
        changed,
        0,
        reason: 'pixels around the tabs that moved with the page',
      );
    },
  );
}
