import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/listen/mini_player.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_abs.dart';
import '../support/fake_anthologies.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';
import '../support/system_bars.dart';

// A SHORT PHONE SHOWS A BOOK (ADR-0143): on a 360 by 640 screen the top, the controls over a shelf and the mini player
// together took the whole page, and the add button stood on the buttons that arrange the shelf.
//
// This knows the screen: the words, where things are drawn and what a press does. It also finds the top surface and the
// shelf's controls by the keys the app gives them, and a cover by its widget, since a cover with no art has no words of
// its own.

void main() {
  late MemoryLibrary lib;
  late FakeListenBackend backend;
  late ListenKit kit;

  const small = Size(360, 640), large = Size(412, 860);

  Future<void> open(
    WidgetTester t, {
    Size size = small,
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
    kit = ListenKit(abs: connected.account, player: listen, prefs: prefs);
    lib = MemoryLibrary();
    for (final title in ['Abc', 'Emma', 'Kim', 'Middlemarch', 'Walden']) {
      await lib.addWork(WorkDraft(title: title, creator: 'A. Writer'));
    }
    await lib.addWork(
      const WorkDraft(
        title: 'Arrival',
        creator: 'A. Writer',
        kind: WorkKind.film,
        year: 2016,
      ),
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
          listen: kit,
        ),
      ),
    );
    await t.pumpAndSettle();
    if (player) {
      backend.push(snapshotOf());
      await t.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
    }
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await t.pumpAndSettle();
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> nextBoard(WidgetTester t) async {
    await t.tap(key('board-next'));
    await t.pumpAndSettle();
  }

  /// The part of the screen a row of the page is read in: under the top and over the mini player (or the tabs),
  /// clear of the 16 the page fades by at each end.
  Rect band(WidgetTester t) {
    final top = t.getRect(key('top-bar-unit')).bottom;
    final foot = find.byType(MiniPlayer).evaluate().isEmpty
        ? t.getRect(find.byType(NavigationBar)).top
        : t.getRect(find.byType(MiniPlayer)).top;
    return Rect.fromLTRB(0, top + 16, t.view.physicalSize.width, foot - 16);
  }

  /// Presses what is seen of the first work: its cover or its [title], of which at least 24 high must show, enough of
  /// a picture or a line of words to know it by.
  Future<void> pressWhatShows(WidgetTester t, String title) async {
    final drawn = [
      t.getRect(find.byType(WorkCover).first),
      t.getRect(find.text(title).first),
    ];
    final seen = [for (final r in drawn) r.intersect(band(t))]
      ..sort((a, b) => b.height.compareTo(a.height));
    expect(
      seen.first.height,
      greaterThanOrEqualTo(24),
      reason: 'drawn at $drawn, the page is read in ${band(t)}',
    );
    await t.tapAt(seen.first.center);
    await t.pumpAndSettle();
  }

  /// Slides the row of controls sideways, as a thumb does, until [of] is wholly in it.
  Future<void> slideTo(WidgetTester t, Finder of) async {
    final row = find
        .ancestor(
          of: key('works-filters'),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    for (var i = 0; i < 100; i++) {
      final r = t.getRect(of), seen = t.getRect(row);
      final left = r.left < seen.left, right = r.right > seen.right;
      if (!left && !right) return;
      await t.drag(row, Offset(right ? -60 : 60, 0));
      await t.pumpAndSettle();
    }
    fail('$of cannot be slid into the row');
  }

  /// The add button's circle as it is drawn.
  Rect addButton(WidgetTester t) => t.getRect(
    find
        .descendant(
          of: find.byType(FloatingActionButton).hitTestable(),
          matching: find.byType(Material),
        )
        .first,
  );

  const arranging = ['works-sort', 'works-group', 'works-stack', 'works-view'];

  testWidgets('at normal text with the mini player, the whole first book '
      'and the whole first film show', (t) async {
    await open(t);
    for (final title in ['Abc', 'Arrival']) {
      expect(find.text(title), findsOneWidget);
      final card = t.getRect(find.byType(WorkTile).first);
      expect(
        card.top,
        greaterThanOrEqualTo(t.getRect(key('top-bar-unit')).bottom),
      );
      expect(card.bottom, lessThanOrEqualTo(band(t).bottom), reason: title);
      await nextBoard(t);
    }
  });

  // the sizes where main showed no book, or had the add button on the controls
  for (final (text, player) in [(1.5, true), (2.0, true), (2.0, false)]) {
    final at =
        'at ${(text * 100).round()}% text, ${player ? 'with' : 'without'} '
        'the mini player';

    testWidgets('a book shows on the Library and opens at a press, $at', (
      t,
    ) async {
      await open(t, text: text, player: player);
      await pressWhatShows(t, 'Abc');
      expect(find.byType(WorkScreen), findsOneWidget);
    });

    testWidgets('a film shows on the Catalogue and opens at a press, $at', (
      t,
    ) async {
      await open(t, text: text, player: player);
      await nextBoard(t);
      await pressWhatShows(t, 'Arrival');
      expect(find.byType(WorkScreen), findsOneWidget);
    });

    testWidgets('the add button stands on no control over the books, $at', (
      t,
    ) async {
      await open(t, text: text, player: player);
      final add = addButton(t);
      for (final k in [
        'works-filters',
        'works-lens-readingNow',
        'works-dock-form',
        ...arranging,
      ]) {
        if (key(k).evaluate().isEmpty) continue;
        expect(add.overlaps(t.getRect(key(k))), isFalse, reason: k);
      }
      expect(add.overlaps(t.getRect(key('top-bar-unit'))), isFalse);
    });
  }

  testWidgets('on a short page every control over the books is a slide away, '
      'and works', (t) async {
    await open(t, text: 1.5);
    // the row slides until the button is on the screen, clear of the add button
    Future<void> press(String k) async {
      await slideTo(t, key(k));
      expect(addButton(t).overlaps(t.getRect(key(k))), isFalse, reason: k);
      await t.tap(key(k));
      await t.pumpAndSettle();
    }

    for (final (menu, choice) in [
      ('works-sort', 'Recently added'),
      ('works-group', 'No grouping'),
    ]) {
      await press(menu);
      expect(find.text(choice), findsOneWidget);
      await t.tapAt(const Offset(4, 4));
      await t.pumpAndSettle();
    }
    await press('works-stack');
    await press('works-view');
    expect(find.byTooltip('Show as a list'), findsOneWidget);
    await press('works-dock-form');
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    await press('works-filters');
    await t.tapAt(const Offset(180, 4));
    await t.pumpAndSettle();
  });

  testWidgets('a filter chosen on a short page is said first, with its way '
      'out', (t) async {
    await open(t, text: 1.5);
    await slideTo(t, key('works-lens-readingNow'));
    await t.tap(key('works-lens-readingNow'));
    await t.pumpAndSettle();
    // on the screen at rest, without sliding
    for (final words in [
      find.text('0 of 5 books'),
      key('works-chip-state-active'),
    ]) {
      final r = t.getRect(words);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.left, lessThan(360));
      expect(
        r.top,
        greaterThanOrEqualTo(t.getRect(key('top-bar-unit')).bottom),
      );
    }
  });

  testWidgets('Quotes and Anthologies show their first one too, at twice the '
      'text', (t) async {
    await open(t, text: 2);
    await nextBoard(t);
    await nextBoard(t);
    // the top and its filters fit over the mini player
    expect(t.takeException(), isNull);
    expect(
      t.getRect(find.text('Favourites')).bottom,
      lessThan(t.getRect(find.byType(MiniPlayer)).top),
    );
    final quote = t.getRect(find.byType(QuoteTile).first);
    expect(quote.intersect(band(t)).height, greaterThanOrEqualTo(24));
    await nextBoard(t);
    final name = t.getRect(find.text('Sea poems'));
    expect(name.intersect(band(t)).height, greaterThanOrEqualTo(24));
  });

  testWidgets('a short phone at large text asks for a search in one word', (
    t,
  ) async {
    await open(t, text: 1.5);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Title or creator'), findsNothing);
  });

  testWidgets('a tall narrow phone at twice the text shows a book too', (
    t,
  ) async {
    await open(t, size: const Size(360, 800), text: 2);
    expect(find.text('Search'), findsOneWidget);
    await pressWhatShows(t, 'Abc');
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('a larger phone at large text keeps the whole hint and the '
      "controls' own rows", (t) async {
    await open(t, size: large, text: 1.5);
    expect(find.text('Title or creator'), findsOneWidget);
    expect(
      t.getRect(key('works-lens-readingNow')).bottom,
      lessThanOrEqualTo(t.getRect(key('works-filters')).top),
    );
    expect(
      t.getRect(key('works-filters')).bottom,
      lessThanOrEqualTo(t.getRect(key('works-count')).top),
    );
  });

  testWidgets('the keyboard does not move the controls about', (t) async {
    await open(t, player: false);
    Rect lens() => t.getRect(key('works-lens-readingNow'));
    expect(
      lens().bottom,
      lessThanOrEqualTo(t.getRect(key('works-filters')).top),
    );
    await t.tap(find.byType(TextField));
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    expect(
      lens().bottom,
      lessThanOrEqualTo(t.getRect(key('works-filters')).top),
    );
  });

  testWidgets('where the page is shorter still, the row of controls ends '
      'before the add button', (t) async {
    await open(t, size: const Size(360, 592), text: 2);
    final add = addButton(t);
    // the part of the row that is drawn and can be pressed: what slides past its end is behind the fade
    final row = t.getRect(
      find
          .ancestor(
            of: key('works-filters'),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    // the button stands at the row's height, so the row must stop short of it
    expect(add.top, lessThan(row.bottom));
    expect(row.right, lessThanOrEqualTo(add.left));
  });
}
