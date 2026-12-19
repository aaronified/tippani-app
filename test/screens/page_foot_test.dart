import 'package:flutter/material.dart';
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
}
