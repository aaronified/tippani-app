import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/mini_player.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_abs.dart';
import '../support/fake_anthologies.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';
import '../support/system_bars.dart';

// A PHONE ON ITS SIDE SHOWS A BOOK (ADR-0149): at 640 by 360 with the mini player up, the player, the tabs and the
// board's top took the whole screen. No book showed and some boards overflowed, which fails a test by itself.
//
// Also Home's add button, which lay over the end of the search box (issue #414).
//
// This knows the screen: the words, where things are drawn and what a press does. It also finds the top surface by the
// key the app gives it.

void main() {
  late FakeListenBackend backend;

  const sideways = Size(640, 360);

  Future<void> open(
    WidgetTester t, {
    Size size = sideways,
    double text = 1,
    bool player = true,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    const bars = FakeViewPadding(top: systemBarTop, bottom: systemBarBottom);
    t.view.padding = bars;
    t.view.viewPadding = bars;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    backend = FakeListenBackend();
    final connected = await connectedAbs(FakeAbs(), account: 'phone');
    final listen = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: listen);
    await prefs.load();
    final lib = MemoryLibrary();
    for (final title in ['Abc', 'Emma', 'Kim']) {
      await lib.addWork(WorkDraft(title: title, creator: 'A. Writer'));
    }
    await lib.addWork(
      const WorkDraft(title: 'Arrival', kind: WorkKind.film, year: 2016),
    );
    await lib.addQuote(const QuoteDraft(text: 'Still waters run deep.'));
    final anthologies = FakeAnthologies();
    await anthologies.create('Sea poems', '');
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          anthologies: anthologies,
          quiz: FakeQuiz(),
          listen: ListenKit(
            abs: connected.account,
            player: listen,
            prefs: prefs,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (player) {
      backend.push(snapshotOf());
      await t.pumpAndSettle();
    }
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  /// The Boards tab, the second: its name may be hidden at large text, so it is pressed by its place.
  Finder boardsTab() => find.byType(NavigationDestination).at(1);

  Finder key(String k) => find.byKey(ValueKey(k));

  /// How much of [f] is in the page's clear part: under its top and over the player and the tabs.
  double seen(WidgetTester t, Finder f) {
    final foot = [
      t.getRect(find.byType(NavigationBar)).top,
      if (find.byType(MiniPlayer).evaluate().isNotEmpty)
        t.getRect(find.byType(MiniPlayer)).top,
    ].reduce((a, b) => a < b ? a : b);
    final page = Rect.fromLTRB(
      0,
      t.getRect(key('top-bar-unit')).bottom,
      t.view.physicalSize.width,
      foot,
    );
    return t.getRect(f).intersect(page).height;
  }

  for (final text in [1.0, 1.5, 2.0]) {
    testWidgets('each board shows its first thing with the player up, text at '
        '$text', (t) async {
      await open(t, text: text);
      await t.tap(boardsTab());
      await t.pumpAndSettle();
      for (final (i, first) in const [
        'Abc',
        'Arrival',
        'Still waters run deep.',
        'Sea poems',
      ].indexed) {
        if (i > 0) {
          await t.tap(key('board-next'));
          await t.pumpAndSettle();
        }
        // the quote card's header stands over its words: at large text the header is what shows
        final shown = i == 2 ? find.text('Note') : find.text(first);
        expect(seen(t, shown.first), greaterThan(8), reason: first);
      }
    });
  }

  testWidgets('the player stands beside the tabs, and still pauses', (t) async {
    await open(t);
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(
      t.getRect(find.byType(MiniPlayer)).left,
      greaterThanOrEqualTo(t.getRect(find.byType(NavigationBar)).right),
    );
    await t.tap(
      find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byTooltip('Pause'),
      ),
    );
    await t.pump();
    expect(backend.calls.map((c) => c.$1), contains('pause'));
  });

  testWidgets('turned upright again, the page takes the player\'s room back', (
    t,
  ) async {
    await open(t, size: const Size(360, 800));
    final upright = t.getRect(find.byType(MiniPlayer));
    t.view.physicalSize = sideways;
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(360, 800);
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(MiniPlayer)), upright);
    expect(
      upright.bottom,
      lessThanOrEqualTo(t.getRect(find.byType(NavigationBar)).top),
    );
  });

  for (final (name, size, text) in [
    ('held sideways', sideways, 1.0),
    ('small, at twice the text', const Size(360, 640), 2.0),
  ]) {
    testWidgets('Home: the search box ends before the add button, $name', (
      t,
    ) async {
      await open(t, size: size, text: text, player: false);
      expect(
        t.getRect(find.byType(TextField)).right,
        lessThanOrEqualTo(t.getRect(find.byType(FloatingActionButton)).left),
      );
    });
  }
}
