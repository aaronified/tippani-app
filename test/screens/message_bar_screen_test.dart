import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/changelog.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

// The message bar at the foot of the app (#344), used as a reader uses it: a press raises it, and what it must not cover
// is then looked at and pressed. This knows the screen, and the player's fake for what a press asked of it.

void main() {
  late MemoryLibrary lib;
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
    for (var i = 1; i <= 8; i++) {
      final q = await lib.addQuote(QuoteDraft(text: 'Saying number $i.'));
      if (i == 1) await lib.setFavorite(q.id, true);
    }
    backend = FakeListenBackend();
    final connected = await connectedAbs(FakeAbs(), account: 'phone');
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
  });

  const sizes = [Size(412, 860), Size(360, 640)];

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(412, 860),
    bool playing = false,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // the phone's clipboard answers, so a Copy goes on to say so
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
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
          // versions enough that the What's new page is longer than the screen
          changelog: [
            for (var i = 30; i > 0; i--)
              ChangelogEntry(
                version: '0.$i.0',
                date: '2026-01-01',
                sections: const {
                  'Fixed': ['Something: it works.'],
                },
              ),
          ],
          listen: kit,
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await t.pumpAndSettle();
    if (playing) {
      backend.push(snapshotOf());
      await t.pumpAndSettle();
      expect(find.byTooltip('Pause'), findsOneWidget);
    }
    backend.calls.clear();
  }

  Finder bar() => find.descendant(
    of: find.byType(SnackBar),
    matching: find.byType(Material),
  );

  Future<void> toTheQuotesBoard(WidgetTester t) async {
    await t.tap(find.text('Boards').last);
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byTooltip('Next board'));
      await t.pumpAndSettle();
    }
  }

  /// A finger drawn up (or down) the middle of the screen.
  Future<void> drag(WidgetTester t, double dy) async {
    await t.dragFrom(t.view.physicalSize.center(Offset.zero), Offset(0, dy));
    await t.pumpAndSettle();
  }

  Future<void> deleteTheFirstQuote(WidgetTester t) async {
    await toTheQuotesBoard(t);
    await t.tap(find.byTooltip('More for this quote').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Delete').last);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await t.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
  }

  testWidgets('a message with Undo goes by itself, after time to press it', (
    t,
  ) async {
    await open(t);
    await deleteTheFirstQuote(t);
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(find.text('Quote deleted'), findsNothing);
  });

  testWidgets('under a screen reader an Undo stays until it is pressed', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(t);
    await deleteTheFirstQuote(t);
    await t.pump(const Duration(minutes: 2));
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(find.textContaining('Saying number'), findsWidgets);
    expect((await lib.quotes()).length, 8);
  });

  Future<void> tab(WidgetTester t, String name) async {
    await t.tap(find.text(name).last);
    await t.pumpAndSettle();
  }

  Future<void> openAboutAndUpdates(WidgetTester t) async {
    await tab(t, 'Settings');
    await t.scrollUntilVisible(
      find.text('About and updates'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('About and updates'));
    await t.pumpAndSettle();
  }

  for (final size in sizes) {
    final named = '${size.width.round()}x${size.height.round()}';

    testWidgets('a message stands clear of the mini player, whose buttons and '
        'times are pressed while it shows ($named)', (t) async {
      await open(t, size: size, playing: true);
      await deleteTheFirstQuote(t);
      final message = t.getRect(bar().first);
      expect(
        message.bottom,
        lessThanOrEqualTo(t.getRect(find.byTooltip('Pause')).top),
      );
      await t.tap(find.byTooltip('Jump back'));
      await t.tap(find.byTooltip('Pause'));
      await t.tap(find.byTooltip('Jump forward'));
      await t.pump();
      expect(backend.methods, ['jump', 'pause', 'jump']);
      // the time left is at the foot of the player: a press there opens the full player
      await t.tap(find.textContaining('-18:'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Next chapter'), findsOneWidget);
    });

    testWidgets('the add button is pressed while a message shows ($named)', (
      t,
    ) async {
      await open(t, size: size);
      await deleteTheFirstQuote(t);
      await tab(t, 'Home');
      expect(find.text('Undo'), findsOneWidget);
      await t.tap(find.byTooltip('Add a quote'));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  }

  // only the small screen has the last row near enough a message to be under it
  for (final playing in [false, true]) {
    final with_ = playing ? 'with the player' : 'with no player';
    testWidgets('the last row of a list is pressed while a message shows '
        '($with_)', (t) async {
      await open(t, size: sizes.last, playing: playing);
      await deleteTheFirstQuote(t);
      await tab(t, 'Settings');
      for (var i = 0; i < 3; i++) {
        await drag(t, -2000);
      }
      expect(find.text('Undo'), findsOneWidget);
      // the foot of the last row is its second line
      final row = find.text('Updates, backup, news, app log');
      expect(
        t.getRect(row).bottom,
        lessThanOrEqualTo(t.getRect(bar().first).top),
      );
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('App log'), findsOneWidget);
    });
  }

  for (final size in sizes) {
    final named = '${size.width.round()}x${size.height.round()}';

    testWidgets('a list at its end comes up with a message, so the row that '
        'raised it can be pressed again ($named)', (t) async {
      var asked = 0;
      // the phone has nothing to open a link with
      const links = MethodChannel('plugins.flutter.io/url_launcher');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(links, (
        call,
      ) async {
        if (call.method == 'launch') asked++;
        return false;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          links,
          null,
        ),
      );
      await open(t, size: size);
      await openAboutAndUpdates(t);
      await t.scrollUntilVisible(
        find.text("What's new"),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await t.tap(find.text("What's new"));
      await t.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        await drag(t, -5000);
      }
      final row = find.text('Every change in full');
      final rest = t.getRect(row);
      await t.tap(row);
      await t.pumpAndSettle();
      final message = t.getRect(bar().first);
      expect(t.getRect(row).bottom, lessThanOrEqualTo(message.top));
      await t.tap(row);
      await t.pumpAndSettle();
      expect(asked, 2);
      // and it is back where it was once the messages have gone
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(t.getRect(row).bottom, moreOrLessEquals(rest.bottom, epsilon: 1));
    });
  }

  testWidgets('a list that is not at its end does not move for a message', (
    t,
  ) async {
    await open(t);
    await toTheQuotesBoard(t);
    await drag(t, -200);
    final copy = find.byIcon(Ti.copy).hitTestable().first;
    final before = t.getRect(copy);
    await t.tap(copy);
    await t.pumpAndSettle();
    expect(find.text('Copied'), findsOneWidget);
    expect(t.getRect(copy), before);
  });

  testWidgets('in a work opened as a sheet, the button at its end is pressed '
      'while a message shows', (t) async {
    await lib.addWork(const WorkDraft(title: 'Sapiens'));
    await open(t);
    await deleteTheFirstQuote(t);
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byTooltip('Previous board'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Sapiens').hitTestable().first);
    await t.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await drag(t, -2000);
    }
    // the sheet and the tabs under it each draw the one message
    expect(find.text('Undo'), findsWidgets);
    await t.tap(find.text('Delete this work'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('on a page opened over the tabs, the button at its foot is '
      'pressed while a message shows', (t) async {
    await open(t);
    await openAboutAndUpdates(t);
    await t.scrollUntilVisible(
      find.text('App log'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.tap(find.text('App log'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Copy'));
    await t.pumpAndSettle();
    expect(find.text('Log copied'), findsOneWidget);
    await t.tap(find.text('Clear the log'));
    await t.pumpAndSettle();
    expect(find.text('Clear the log?'), findsOneWidget);
  });
}
