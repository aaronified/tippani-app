import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/harness/harness.dart' show SystemBackupPicker;
import 'package:tippani/screens/dashboard_screen.dart';
import 'package:tippani/screens/listen/abs_book_screen.dart';
import 'package:tippani/screens/listen/abs_browse_screen.dart';
import 'package:tippani/screens/listen/abs_cover.dart';
import 'package:tippani/screens/listen/abs_look.dart';
import 'package:tippani/screens/listen/continue_row.dart';
import 'package:tippani/screens/listen/floating_player.dart';
import 'package:tippani/screens/listen/history_screen.dart';
import 'package:tippani/screens/listen/mini_player.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

import '../support/empty_state.dart';
import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

void main() {
  late FakeAbs server;
  late FakeTippani tippani;
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAbs();
    backend = FakeListenBackend();
    final connected = await connectedAbs(server, account: 'phone');
    tippani = connected.server;
    final abs = connected.account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
    // loading the settings told the player; the tests look at what the screens send
    backend.calls.clear();
  });

  Future<void> show(WidgetTester t, Widget screen) async {
    // tall, so the whole screen is built: a list builds only what is in view
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(home: screen),
      ),
    );
    // the screens run a timer while they play: take them down before the test ends
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Future<void> loaded(WidgetTester t, {Object? snapshot}) async {
    backend.push(snapshot ?? snapshotOf());
    await t.pump();
    await t.pump();
  }

  group('the full player', () {
    testWidgets('shows the chapter, the author and the five controls', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Yuval Noah Harari'), findsOneWidget);
      expect(find.byTooltip('Previous chapter'), findsOneWidget);
      expect(find.byTooltip('Jump back'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.byTooltip('Jump forward'), findsOneWidget);
      expect(find.byTooltip('Next chapter'), findsOneWidget);
      expect(find.text('10 s'), findsNWidgets(2));
      expect(find.text('STREAMED'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
    });

    testWidgets('the book is named under the cover and the chapter over its '
        'bar', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.text('One'), findsOneWidget);
      // the book's name is above the chapter's, which sits on the line of the chapter's times
      final book = t.getCenter(find.text('Sapiens')).dy;
      final chapter = t.getCenter(find.text('One')).dy;
      expect(chapter, greaterThan(book));
      // and it sits just over the chapter's bar
      final bar = t.getRect(find.byKey(const ValueKey('player-bar')));
      expect(chapter, lessThan(bar.center.dy));
      expect(chapter, greaterThan(bar.top - 40));
    });

    testWidgets(
      'the five controls share one centre line, the labels under it',
      (t) async {
        await show(t, PlayerScreen(kit: kit));
        await loaded(t);
        double mid(String tip) => t.getCenter(find.byTooltip(tip)).dy;
        final line = mid('Pause');
        for (final tip in [
          'Previous chapter',
          'Jump back',
          'Jump forward',
          'Next chapter',
        ]) {
          expect(mid(tip), closeTo(line, 0.5), reason: tip);
        }
        // the amount is written below the glyph's centre, and does not move it
        for (final label in t.widgetList<Text>(find.text('10 s'))) {
          expect(label.data, '10 s');
        }
        expect(t.getCenter(find.text('10 s').first).dy, greaterThan(line + 10));
      },
    );

    testWidgets('the phone\'s clock and battery are drawn light over the '
        'black player, in the light theme too', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.pump();
      final style = SystemChrome.latestStyle;
      expect(style?.statusBarIconBrightness, Brightness.light);
      expect(style?.statusBarBrightness, Brightness.dark);
    });

    testWidgets('the top row is one row: collapse, the method and the menu', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      final a = t.getCenter(find.byKey(const ValueKey('player-collapse'))).dy;
      final b = t.getCenter(find.byKey(const ValueKey('player-method'))).dy;
      final c = t.getCenter(find.byKey(const ValueKey('player-more'))).dy;
      expect(b, closeTo(a, 0.5));
      expect(c, closeTo(a, 0.5));
    });

    testWidgets('pause, jump and chapter buttons drive the native player', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.byTooltip('Pause'));
      await t.tap(find.byTooltip('Jump back'));
      await t.tap(find.byTooltip('Jump forward'));
      await t.tap(find.byTooltip('Next chapter'));
      await t.tap(find.byTooltip('Previous chapter'));
      await t.pump();
      expect(backend.methods, [
        'pause',
        'jump',
        'jump',
        'skipChapter',
        'skipChapter',
      ]);
      expect(backend.calls[1].$2!['seconds'], -10);
      expect(backend.calls[2].$2!['seconds'], 10);
      expect(backend.calls[3].$2!['direction'], 1);
      expect(backend.calls[4].$2!['direction'], -1);
    });

    testWidgets(
      'the bookmark mark is lit for the whole of a bookmark, and again each time its lines are heard',
      (t) async {
        await show(t, PlayerScreen(kit: kit));
        backend.pushBookmarks([
          {
            'uuid': 'u1',
            'itemId': 'li-1',
            'bookTitle': 'Sapiens',
            'positionSeconds': 50.0,
            'state': 'clipped',
            'clipStartSeconds': 20.0,
            'clipSeconds': 60.0,
            'createdAt': 1,
          },
        ]);
        await loaded(t, snapshot: snapshotOf(position: 30.5));
        expect(find.byIcon(Ti.bookmarkFilled), findsOneWidget);
        // heard again further on
        await loaded(t, snapshot: snapshotOf(position: 79.0));
        expect(find.byIcon(Ti.bookmarkFilled), findsOneWidget);
        // past it, the mark is not lit
        await loaded(t, snapshot: snapshotOf(position: 300));
        expect(find.byIcon(Ti.bookmarkFilled), findsNothing);
        // and lit again when the same lines come round
        await loaded(t, snapshot: snapshotOf(position: 25));
        expect(find.byIcon(Ti.bookmarkFilled), findsOneWidget);
      },
    );

    testWidgets('a paused book offers Play', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t, snapshot: snapshotOf(playing: false));
      await t.tap(find.byTooltip('Play'));
      expect(backend.methods, ['resume']);
    });

    testWidgets('dragging the bar seeks on release, not while dragging', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      final slider = find.byKey(const ValueKey('player-bar'));
      final gesture = await t.startGesture(t.getCenter(slider));
      await gesture.moveBy(const Offset(100, 0));
      await t.pump();
      expect(backend.methods.where((m) => m == 'seek'), isEmpty);
      await gesture.up();
      await t.pump();
      expect(backend.methods.where((m) => m == 'seek'), hasLength(1));
    });

    testWidgets('the speed sheet sets a preset and steps by a tenth', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.text('1x'));
      await t.pumpAndSettle();
      await t.tap(find.text('1.5x'));
      await t.pump();
      expect(backend.calls.last.$1, 'setSpeed');
      expect(backend.calls.last.$2!['speed'], 1.5);
      await t.tap(find.byTooltip('+0.1'));
      await t.pump();
      expect(backend.calls.last.$2!['speed'], 1.1);
    });

    testWidgets('the speed stops at 2x: no 3x preset, and plus stays at 2', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t, snapshot: snapshotOf(speed: 2));
      await t.tap(find.text('2x'));
      await t.pumpAndSettle();
      expect(find.text('3x'), findsNothing);
      await t.tap(find.byTooltip('+0.1'));
      await t.pump();
      expect(backend.calls.last.$1, 'setSpeed');
      expect(backend.calls.last.$2!['speed'], 2.0);
    });

    testWidgets('the speed and sleep timer sheets are equally wide, as wide '
        'as a sheet goes', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      final widths = <double>[];
      for (final tip in ['Playback speed', 'Sleep timer']) {
        await t.tap(find.byTooltip(tip));
        await t.pumpAndSettle();
        widths.add(
          t
              .getSize(
                find
                    .descendant(
                      of: find.byType(BottomSheet),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .width,
        );
        await t.tapAt(const Offset(400, 40));
        await t.pumpAndSettle();
      }
      // 640 is the widest a Material sheet is drawn, on this 800-wide screen
      expect(widths, [640, 640]);
    });

    testWidgets('the sleep timer sheet starts a timer', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.byTooltip('Sleep timer'));
      await t.pumpAndSettle();
      await t.tap(find.text('15 minutes'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'setSleepTimer');
      expect(backend.calls.last.$2!['minutes'], 15);
    });

    testWidgets('a running sleep timer can be cancelled', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(
        t,
        snapshot: {...snapshotOf(), 'sleepRemainingSeconds': 600},
      );
      expect(find.text('10 min'), findsOneWidget);
      await t.tap(find.byTooltip('Sleep timer'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel the timer'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'cancelSleepTimer');
    });

    testWidgets('the chapters sheet goes to a chapter', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.byTooltip('Chapters'));
      await t.pumpAndSettle();
      expect(find.text('2 chapters'), findsOneWidget);
      await t.tap(find.text('Two'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'seek');
      expect(backend.calls.last.$2!['seconds'], 600.5);
    });

    testWidgets('a bookmark is made with a note that starts as the date', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.byTooltip('Your bookmarks'));
      await t.pumpAndSettle();
      expectEmptyState(t, 'No bookmarks yet.');
      await t.tap(find.textContaining('Create bookmark at'));
      await t.pumpAndSettle();
      // the note field starts with the date and time
      final field = t.widget<TextField>(find.byType(TextField).last);
      expect(
        field.controller!.text,
        matches(RegExp(r'^\d{1,2} [A-Z][a-z]+ \d{4}, \d\d:\d\d$')),
      );
      await t.enterText(find.byType(TextField).last, 'Marked');
      await t.tap(find.widgetWithText(FilledButton, 'Create bookmark'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'addBookmark');
      expect(backend.calls.last.$2!['title'], 'Marked');
      // it shows in the list at once
      expect(find.text('Marked'), findsOneWidget);
    });

    testWidgets('the whole starting note shows in its box on a narrow phone', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await t.binding.setSurfaceSize(const Size(360, 740));
      await loaded(t);
      await t.tap(find.byTooltip('Your bookmarks'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Create bookmark at'));
      await t.pumpAndSettle();
      final box = find.byType(EditableText).last;
      final words = t.state<EditableTextState>(box).renderEditable;
      // the first character is inside the box, not scrolled out of it
      final first = words.getLocalRectForCaret(const TextPosition(offset: 0));
      expect(first.left, greaterThanOrEqualTo(0));
      expect(first.top, greaterThanOrEqualTo(0));
    });

    testWidgets(
      'earlier bookmarks come from the server and open at their time',
      (t) async {
        server.bookmarks[100] = {
          'libraryItemId': 'li-1',
          'time': 100,
          'title': 'Great line',
          'createdAt': 1,
        };
        await show(t, PlayerScreen(kit: kit));
        await loaded(t);
        await t.tap(find.byTooltip('Your bookmarks'));
        await t.pumpAndSettle();
        expect(find.text('Great line'), findsOneWidget);
        await t.tap(find.text('Great line'));
        await t.pumpAndSettle();
        expect(backend.calls.last.$1, 'seek');
        expect(backend.calls.last.$2!['seconds'], 100);
      },
    );

    testWidgets('a sync that failed twice says so under the title, with its '
        'reason a tap away', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t, snapshot: {...snapshotOf(), 'syncFailed': true});
      expect(find.text('Progress sync failed'), findsOneWidget);
      expect(
        t.getRect(find.text('Progress sync failed')).top,
        greaterThan(t.getRect(find.text('Sapiens')).bottom - 1),
      );
      await t.tap(find.text('Progress sync failed'));
      await t.pumpAndSettle();
      expect(find.textContaining('kept on this phone'), findsOneWidget);
    });

    testWidgets('a book that would not play says why, and Try again plays it '
        'again', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(
        t,
        snapshot: {...snapshotOf(playing: false), 'error': 'server'},
      );
      expect(find.text('The server would not send the audio'), findsOneWidget);
      // the words stand under the author, who stays
      expect(
        t.getRect(find.text('The server would not send the audio')).top,
        greaterThan(t.getRect(find.text('Yuval Noah Harari')).bottom),
      );
      await t.tap(find.text('Try again'));
      await t.pump();
      expect(backend.methods.last, 'resume');
    });

    testWidgets('a sign-in turned down says so, with nothing to try again', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(
        t,
        snapshot: {...snapshotOf(playing: false), 'error': 'unauthorised'},
      );
      expect(
        find.text('Audiobookshelf did not accept the sign-in'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('settings: the two bars and the jump amount', (t) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      await t.tap(find.byTooltip('Player settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Show chapter progress'));
      await t.pumpAndSettle();
      expect(kit.prefs.chapterTrack, isTrue);
      expect(kit.prefs.totalTrack, isTrue);
      await t.tap(find.text('Show whole-book progress'));
      await t.pumpAndSettle();
      expect(kit.prefs.totalTrack, isFalse);
      expect(kit.prefs.chapterTrack, isTrue);
      // the native player is told
      expect(
        backend.calls
            .where((c) => c.$1 == 'setSettings')
            .last
            .$2!['chapterTrack'],
        isTrue,
      );
    });

    testWidgets('closing the player stops it, from the player itself', (
      t,
    ) async {
      await show(t, PlayerScreen(kit: kit));
      await loaded(t);
      // the chevron only shrinks it to the mini player, and says so; the cross beside the menu closes it
      expect(find.byTooltip('Shrink to the mini player'), findsOneWidget);
      await t.tap(find.byTooltip('Close the player'));
      await t.pumpAndSettle();
      // unloaded, not only paused: the book does not stay behind on the native side (ADR-0081)
      expect(backend.methods.last, 'close');
    });
  });

  group('the mini player', () {
    testWidgets('is nothing until a book is loaded, then shows it', (t) async {
      await show(t, Scaffold(body: MiniPlayer(kit: kit)));
      expect(find.byType(InkWell), findsNothing);
      await loaded(t);
      expect(find.text('Sapiens | One'), findsOneWidget);
      await t.tap(find.byTooltip('Pause'));
      expect(backend.methods.last, 'pause');
    });

    testWidgets('reads dark on a light theme and light on a dark one', (
      t,
    ) async {
      Future<Color?> authorColour(ThemeMode mode) async {
        await t.binding.setSurfaceSize(const Size(800, 2200));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(
          L10nScope(
            l10n: L10n(deviceLanguage: 'en'),
            child: MaterialApp(
              theme: ThemeData.light(),
              darkTheme: ThemeData.dark(),
              themeMode: mode,
              home: Scaffold(body: MiniPlayer(kit: kit)),
            ),
          ),
        );
        await loaded(t);
        // the theme change is animated
        await t.pump(const Duration(seconds: 1));
        final author = t.widget<Text>(find.text('Yuval Noah Harari').first);
        addTearDown(() => t.pumpWidget(const SizedBox()));
        return author.style?.color;
      }

      final onLight = await authorColour(ThemeMode.light);
      expect(onLight!.computeLuminance(), lessThan(0.2));
      final onDark = await authorColour(ThemeMode.dark);
      expect(onDark!.computeLuminance(), greaterThan(0.5));
    });
  });

  group('the mini player layout', () {
    testWidgets(
      'cover, buttons and play share a line, the title stops short of them',
      (t) async {
        await show(t, Scaffold(body: MiniPlayer(kit: kit)));
        await loaded(t);
        final cover = t.getCenter(find.byKey(const ValueKey('mini-cover'))).dy;
        final play = t.getCenter(find.byKey(const ValueKey('mini-play'))).dy;
        final back = t.getCenter(find.byTooltip('Jump back')).dy;
        final fwd = t.getCenter(find.byTooltip('Jump forward')).dy;
        expect(play, closeTo(cover, 0.5));
        expect(back, closeTo(cover, 0.5));
        expect(fwd, closeTo(cover, 0.5));
        // the title area ends before the first button starts
        final title = t.getRect(find.text('Yuval Noah Harari'));
        expect(
          title.right,
          lessThanOrEqualTo(t.getRect(find.byTooltip('Jump back')).left),
        );
        // no dead space under the bar: the block is as tall as its content
        final block = t.getSize(find.byType(MiniPlayer));
        expect(block.height, lessThan(120));
      },
    );
  });

  group('at 150% text', () {
    Widget big(Widget child) => Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child,
      ),
    );

    // a line of text is shown whole when its box is as tall as the text it holds; a box sized for 100% cuts it
    void shownWhole(WidgetTester t, String text) {
      final p = t.renderObject<RenderParagraph>(find.text(text).first);
      expect(
        p.size.height,
        greaterThanOrEqualTo(p.getMinIntrinsicHeight(p.size.width) - 0.5),
        reason: '"$text" is cut',
      );
    }

    testWidgets('the player\'s titles and speed are shown whole, and '
        'the title stays clear of the author', (t) async {
      await show(t, big(PlayerScreen(kit: kit)));
      await loaded(t);
      shownWhole(t, 'Sapiens');
      shownWhole(t, 'One');
      shownWhole(t, '1x');
      expect(
        t.getRect(find.text('Sapiens')).bottom,
        lessThanOrEqualTo(t.getRect(find.text('Yuval Noah Harari')).top + 0.5),
      );
    });

    testWidgets('an audiobook\'s labels grow with the text, so a word is not '
        'broken in two', (t) async {
      await show(t, big(AbsBookScreen(kit: kit, itemId: 'li-1')));
      await t.pumpAndSettle();
      // one line, at the size the reader chose: a box sized for 100% text broke "Length" after its fifth letter
      final label = t.getSize(find.text('Length'));
      expect(label.height, lessThan(14 * 1.5 * 1.5));
      // and the length itself is an amount of time, written as the app writes every amount
      expect(find.text('19 min'), findsOneWidget);
    });

    testWidgets('the mini player\'s title is shown whole, clear of the '
        'author, and the jump numbers stay inside their rings', (t) async {
      await show(t, big(Scaffold(body: MiniPlayer(kit: kit))));
      await loaded(t);
      shownWhole(t, 'Sapiens | One');
      expect(
        t.getRect(find.text('Sapiens | One')).bottom,
        lessThanOrEqualTo(t.getRect(find.text('Yuval Noah Harari')).top + 0.5),
      );
      for (final tip in ['Jump back', 'Jump forward']) {
        final ring = t.getRect(
          find.descendant(
            of: find.byTooltip(tip),
            matching: find.byType(JumpIcon),
          ),
        );
        final number = t.getRect(
          find.descendant(of: find.byTooltip(tip), matching: find.text('10')),
        );
        expect(ring.contains(number.topLeft), isTrue, reason: tip);
        expect(ring.contains(number.bottomRight), isTrue, reason: tip);
      }
    });
    testWidgets('a mini player title that fits at 100% but not at 150% '
        'scrolls instead of being cut', (t) async {
      await show(t, big(Scaffold(body: MiniPlayer(kit: kit))));
      await loaded(
        t,
        snapshot: {...snapshotOf(), 'title': 'Sapiens: A Brief History'},
      );
      expect(
        find.ancestor(
          of: find.text('Sapiens: A Brief History | One'),
          matching: find.byType(Scrollable),
        ),
        findsOneWidget,
      );
    });
  });

  // LARGE TEXT on a phone's width, under the app's own theme, whose icons grow with the words (issue #318)
  group('at large text on a phone', () {
    Future<void> phone(
      WidgetTester t,
      Widget home,
      double scale, {
      double width = 412,
    }) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            theme: buildTheme(const ColorScheme.light()),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      addTearDown(() => t.pumpWidget(const SizedBox()));
    }

    for (final (scale, width) in [(1.5, 412.0), (2.0, 360.0)]) {
      testWidgets('the mini player\'s buttons grow without colliding, at '
          '${(scale * 100).round()}% on ${width.round()}', (t) async {
        await phone(
          t,
          Scaffold(body: MiniPlayer(kit: kit)),
          scale,
          width: width,
        );
        await loaded(t);
        expect(t.takeException(), isNull);
        Rect of(String tip) => t.getRect(
          find.descendant(
            of: find.byTooltip(tip),
            matching: find.byType(JumpIcon),
          ),
        );
        final play = t.getRect(find.byKey(const ValueKey('mini-play')));
        expect(of('Jump back').right, lessThanOrEqualTo(play.left));
        expect(of('Jump forward').left, greaterThanOrEqualTo(play.right));
        // the glyph is drawn inside its own ring's box, which grew with it
        final glyph = t.getRect(
          find.descendant(
            of: find.byTooltip('Jump back'),
            matching: find.byType(Icon),
          ),
        );
        expect(of('Jump back').width, closeTo(32 * scale, 0.5));
        expect(
          of('Jump back').inflate(0.5).contains(glyph.bottomRight),
          isTrue,
        );
        // and the title keeps room to be read
        expect(
          t.getSize(find.text('Yuval Noah Harari')).width,
          greaterThan(120),
        );
      });
    }

    testWidgets('a Continue listening tile widens with its title', (t) async {
      await phone(t, Scaffold(body: ContinueListeningRow(kit: kit)), 1.5);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(AbsCover)).width, 144);
      expect(t.getSize(find.text('Sapiens')).height, lessThan(36));
    });
  });

  // Issue #331, on a phone's width under the app's own theme
  group('the player and the mini player on a phone', () {
    Future<void> phone(
      WidgetTester t,
      Widget home, {
      Size size = const Size(412, 860),
      double scale = 1,
      ThemeData? theme,
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            theme: theme ?? buildTheme(const ColorScheme.light()),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      addTearDown(() => t.pumpWidget(const SizedBox()));
    }

    final cover = find.byKey(const ValueKey('player-cover'));
    final title = find.byKey(const ValueKey('player-title'));

    // every thing that can go wrong, as the player reports it and as it is said
    const errors = [
      ('unauthorised', 'Audiobookshelf did not accept the sign-in'),
      ('network', 'The server could not be reached'),
      ('server', 'The server would not send the audio'),
      ('other', 'The audio could not be played'),
    ];

    /// Drawn at the size it was laid out at: a box that scales its child down leaves the two apart.
    void atReadersSize(WidgetTester t, Finder f) {
      expect(
        t.getRect(f).height,
        closeTo(t.getSize(f).height, 0.01),
        reason: '$f is drawn smaller',
      );
      expect(t.getRect(f).width, closeTo(t.getSize(f).width, 0.01));
    }

    // screens where the cover is still a picture with the room for an error kept beside it
    for (final (size, scale) in [
      (const Size(412, 860), 1.0),
      (const Size(412, 860), 1.5),
      (const Size(360, 640), 1.0),
    ]) {
      final at =
          '${(scale * 100).round()}% on ${size.width.round()}x'
          '${size.height.round()}';
      testWidgets('an error moves neither the cover nor the title, and is '
          'said whole under the author, at $at', (t) async {
        await phone(
          t,
          PlayerScreen(kit: kit),
          size: size,
          scale: scale,
        );
        await loaded(t);
        final before = (t.getRect(cover), t.getRect(title));
        expect(before.$1.width, greaterThanOrEqualTo(120));
        expect(before.$2.top, greaterThanOrEqualTo(before.$1.bottom + 8));
        for (final (error, said) in errors) {
          await loaded(
            t,
            snapshot: {...snapshotOf(playing: false), 'error': error},
          );
          expect(t.takeException(), isNull);
          expect((t.getRect(cover), t.getRect(title)), before, reason: error);
          final words = find.text(said);
          atReadersSize(t, words);
          expect(
            t.getRect(words).top,
            greaterThanOrEqualTo(
              t.getRect(find.text('Yuval Noah Harari')).bottom,
            ),
          );
          expect(
            t.getRect(find.byKey(const ValueKey('player-problem'))).bottom,
            lessThanOrEqualTo(
              t.getRect(find.byKey(const ValueKey('player-bar'))).top,
            ),
          );
        }
      });
    }

    // large text on a small phone, where keeping that room would shrink the cover to a thumbnail
    for (final scale in [1.5, 2.0]) {
      testWidgets('the cover has the room until something goes wrong, and '
          'then nothing overlaps, at ${(scale * 100).round()}% on 360x640', (
        t,
      ) async {
        await phone(
          t,
          PlayerScreen(kit: kit),
          size: const Size(360, 640),
          scale: scale,
        );
        await loaded(t);
        expect(t.getSize(cover).width, greaterThanOrEqualTo(120));
        for (final (error, said) in errors) {
          await loaded(
            t,
            snapshot: {...snapshotOf(playing: false), 'error': error},
          );
          expect(t.takeException(), isNull);
          final words = find.text(said);
          atReadersSize(t, words);
          // the cover, the title, the author, the words and the bar, each under the one before
          final author = t.getRect(find.text('Yuval Noah Harari'));
          final side = t.getSize(cover).width;
          if (side > 0) {
            expect(side, greaterThanOrEqualTo(40), reason: 'a speck');
            expect(
              t.getRect(title).top,
              greaterThanOrEqualTo(t.getRect(cover).bottom),
            );
          }
          expect(author.top, greaterThanOrEqualTo(t.getRect(title).bottom - 1));
          expect(t.getRect(words).top, greaterThanOrEqualTo(author.bottom));
          final problem = t.getRect(
            find.byKey(const ValueKey('player-problem')),
          );
          expect(
            problem.bottom,
            lessThanOrEqualTo(
              t.getRect(find.byKey(const ValueKey('player-bar'))).top + 0.5,
            ),
            reason: error,
          );
        }
      });
    }

    for (final (size, scale) in [
      (const Size(412, 860), 1.0),
      (const Size(412, 860), 1.5),
      (const Size(360, 640), 1.0),
      (const Size(360, 640), 1.5),
      (const Size(360, 640), 2.0),
    ]) {
      final at =
          '${(scale * 100).round()}% on ${size.width.round()}x'
          '${size.height.round()}';
      testWidgets('nothing on the player sits on anything else, at $at', (
        t,
      ) async {
        await phone(
          t,
          PlayerScreen(kit: kit),
          size: size,
          scale: scale,
        );
        await loaded(t, snapshot: {...snapshotOf(), 'sleepEndOfChapter': true});
        expect(t.takeException(), isNull);
        // the cover is a picture still, not a dot
        expect(t.getSize(cover).width, greaterThanOrEqualTo(120));
        final bar = t.getRect(find.byKey(const ValueKey('player-bar')));
        // the times are clear of the track and its thumb
        final times = t.getRect(find.textContaining('-').first);
        final track = t.getRect(find.byType(AbsBar).last);
        expect(times.bottom, lessThanOrEqualTo(track.top - 4));
        // each jump's glyph is over its amount
        for (final tip in ['Jump back', 'Jump forward']) {
          final glyph = t.getRect(
            find.descendant(
              of: find.byTooltip(tip),
              matching: find.byType(Icon),
            ),
          );
          final amount = t.getRect(
            find.descendant(
              of: find.byTooltip(tip),
              matching: find.text('10 s'),
            ),
          );
          expect(amount.top, greaterThanOrEqualTo(glyph.bottom - 0.5));
          expect(glyph.top, greaterThanOrEqualTo(bar.bottom - 0.5));
          // and the row under the buttons starts below the amount
          expect(
            t.getRect(find.byIcon(Ti.list)).top,
            greaterThanOrEqualTo(amount.bottom - 0.5),
          );
        }
        expect(
          t.getRect(find.text('End of chapter')).bottom,
          lessThanOrEqualTo(size.height),
        );
      });
    }

    for (final (size, scale) in [
      (const Size(640, 360), 1.0),
      (const Size(640, 360), 1.5),
      (const Size(640, 360), 2.0),
      (const Size(860, 412), 2.0),
    ]) {
      final at =
          '${(scale * 100).round()}% on ${size.width.round()}x'
          '${size.height.round()}';
      testWidgets('lying down nothing is drawn smaller than the reader\'s '
          'text, and every button can be pressed, at $at', (t) async {
        await phone(
          t,
          PlayerScreen(kit: kit),
          size: size,
          scale: scale,
        );
        await loaded(t);
        expect(t.takeException(), isNull);
        for (final f in [
          find.text('10 s').first,
          find.text('10 s').last,
          find.text('1x'),
          find.text('Yuval Noah Harari', skipOffstage: false),
        ]) {
          atReadersSize(t, f);
        }
        // the speed and the jump amounts are as large as the reader asked
        expect(
          t.getSize(find.text('10 s').first).height,
          closeTo(10 * 1.25 * scale, 1),
        );
        for (final tip in [
          'Previous chapter',
          'Jump back',
          'Pause',
          'Jump forward',
          'Next chapter',
          'Your bookmarks',
          'Playback speed',
          'Sleep timer',
          'Chapters',
        ]) {
          final area = t.getRect(find.byTooltip(tip));
          expect(area.width, greaterThanOrEqualTo(44), reason: tip);
          expect(area.height, greaterThanOrEqualTo(44), reason: tip);
          expect(area.bottom, lessThanOrEqualTo(size.height), reason: tip);
        }
        // what does not fit is a drag away
        await t.drag(find.byTooltip('Pause'), const Offset(0, 400));
        await t.pumpAndSettle();
        expect(title.hitTestable(), findsOneWidget);
        expect(t.getRect(title).top, greaterThanOrEqualTo(48));
        await loaded(
          t,
          snapshot: {...snapshotOf(playing: false), 'error': 'server'},
        );
        expect(t.takeException(), isNull);
        final words = find.text('The server would not send the audio');
        atReadersSize(t, words);
        expect(words.hitTestable(), findsOneWidget);
      });
    }

    testWidgets('lying down, the fade is on the side there is more', (t) async {
      await phone(
        t,
        PlayerScreen(kit: kit),
        size: const Size(640, 360),
        scale: 2,
      );
      await loaded(t);
      await t.pumpAndSettle();
      EdgeMask mask() => t.widget<EdgeMask>(
        find.ancestor(of: title, matching: find.byType(EdgeMask)),
      );
      // shown from the foot: the buttons, with the rest above
      expect((mask().before, mask().after), (true, false));
      await t.drag(find.byTooltip('Pause'), const Offset(0, 400));
      await t.pumpAndSettle();
      expect((mask().before, mask().after), (false, true));
    });

    for (final size in [const Size(360, 640), const Size(640, 360)]) {
      testWidgets('a swipe down still closes the player where everything fits, '
          'on ${size.width.round()}x${size.height.round()}', (t) async {
        await phone(
          t,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => PlayerScreen(kit: kit)),
              ),
              child: const Text('open'),
            ),
          ),
          size: size,
        );
        await t.tap(find.text('open'));
        await loaded(t);
        await t.pumpAndSettle();
        await t.fling(find.byTooltip('Pause'), const Offset(0, 200), 2000);
        await t.pumpAndSettle();
        expect(find.byType(PlayerScreen), findsNothing);
      });
    }

    testWidgets('the method and the chapter are in the middle, the lower row '
        'stands under the buttons, and the end is 0:00', (t) async {
      await phone(t, PlayerScreen(kit: kit));
      await loaded(t);
      final play = t.getCenter(find.byTooltip('Pause')).dx;
      expect(play, closeTo(206, 0.5));
      for (final f in [
        find.byKey(const ValueKey('player-method')),
        find.byKey(const ValueKey('player-chapter')),
      ]) {
        expect(t.getCenter(f).dx, closeTo(play, 1));
      }
      for (final (under, over) in [
        ('Your bookmarks', 'Previous chapter'),
        ('Playback speed', 'Jump back'),
        ('Sleep timer', 'Jump forward'),
        ('Chapters', 'Next chapter'),
      ]) {
        expect(
          t.getCenter(find.byTooltip(under)).dx,
          closeTo(t.getCenter(find.byTooltip(over)).dx, 0.5),
          reason: under,
        );
      }
      await loaded(t, snapshot: snapshotOf(position: 1147.6, chapterIndex: 1));
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('-0:00'), findsNothing);
    });

    testWidgets('a running sleep timer says what is left in the app\'s type '
        'and accent under its moon', (t) async {
      const scheme = ColorScheme.light(inversePrimary: Color(0xFFFFB4A1));
      await phone(t, PlayerScreen(kit: kit), theme: buildTheme(scheme));
      for (final (seconds, chapter, words) in [
        (3599, false, '59 min'),
        (600, false, '10 min'),
        (null, true, 'End of chapter'),
      ]) {
        await loaded(
          t,
          snapshot: {
            ...snapshotOf(speed: 0.5),
            'sleepRemainingSeconds': seconds,
            'sleepEndOfChapter': chapter,
          },
        );
        final style = t.widget<Text>(find.text(words)).style!;
        expect(style.color, scheme.inversePrimary, reason: words);
        expect(style.fontFamily, isNull);
        expect(t.widget<Text>(find.text('0.5x')).style!.fontFamily, isNull);
        expect(
          t.getRect(find.text(words)).top,
          greaterThan(t.getCenter(find.byTooltip('Sleep timer')).dy),
        );
      }
    });

    testWidgets('every player sheet has its title at the start, and the '
        'settings are named plainly', (t) async {
      await phone(t, PlayerScreen(kit: kit));
      await loaded(t);
      for (final (tip, heading) in [
        ('Player settings', 'Player settings'),
        ('Playback speed', 'Playback speed'),
        ('Sleep timer', 'Sleep timer'),
        ('Chapters', '2 chapters'),
        ('Your bookmarks', 'Your bookmarks'),
      ]) {
        await t.tap(find.byTooltip(tip));
        await t.pumpAndSettle();
        expect(t.getTopLeft(find.text(heading)).dx, 24, reason: heading);
        if (tip == 'Player settings') {
          expect(find.text('Show whole-book progress'), findsOneWidget);
          expect(find.text('Show chapter progress'), findsOneWidget);
          expect(find.text('Show times at the playing speed'), findsOneWidget);
        }
        await t.tapAt(const Offset(200, 30));
        await t.pumpAndSettle();
      }
    });

    testWidgets('the mini player is the tab bar\'s surface, with no close '
        'button and its times in the app\'s type', (t) async {
      await phone(
        t,
        Scaffold(body: MiniPlayer(kit: kit)),
        size: const Size(360, 640),
      );
      await loaded(t);
      final card = find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byType(FloatingControl),
      );
      expect(card, findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(t.getRect(card), t.getRect(find.byType(MiniPlayer)));
      expect(find.byTooltip('Close the player'), findsNothing);
      expect(t.widget<Text>(find.text('0:30')).style!.fontFamily, uiFont);
    });

    for (final width in [360.0, 412.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('the mini player keeps one margin on both sides, at '
            '${(scale * 100).round()}% and ${width.round()} wide', (t) async {
          await phone(
            t,
            Scaffold(body: MiniPlayer(kit: kit)),
            size: Size(width, 860),
            scale: scale,
          );
          await loaded(t);
          expect(t.takeException(), isNull);
          final card = t.getRect(find.byType(FloatingControl));
          final cover = t.getRect(find.byKey(const ValueKey('mini-cover')));
          final bar = t.getRect(find.byType(AbsBar));
          final margin = cover.left - card.left;
          expect(bar.left - card.left, closeTo(margin, 0.5));
          expect(card.right - bar.right, closeTo(margin, 0.5));
          final ring = t.getRect(
            find.descendant(
              of: find.byTooltip('Jump forward'),
              matching: find.byType(Icon),
            ),
          );
          if (ring.top > cover.bottom) {
            // the buttons have a line of their own, in the middle of the card
            expect(
              t.getCenter(find.byKey(const ValueKey('mini-play'))).dx,
              closeTo(card.center.dx, 0.5),
            );
          } else {
            // the ring reaches 21 of its square's 24: what is seen of it is as far in as the cover
            expect(
              card.right - ring.right + ring.width * 3 / 24,
              closeTo(margin, 0.5),
            );
          }
        });
      }
    }

    testWidgets('a row passing the end of the page above the player fades '
        'out there', (t) async {
      final page = GlobalKey();
      await phone(
        t,
        RepaintBoundary(
          key: page,
          child: Scaffold(
            backgroundColor: const Color(0xFF0000FF),
            body: FloatingPlayer(
              kit: kit,
              child: const ColoredBox(
                color: Color(0xFFFF0000),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await loaded(t);
      await t.pumpAndSettle();
      final end = t.getRect(find.byType(ColoredBox).first).bottom;
      final top = t.getRect(find.byType(MiniPlayer)).top;
      final red = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == const Color(0xFFFF0000),
      );
      final foot = t.getRect(red).bottom;
      expect(foot, lessThanOrEqualTo(top), reason: '$end');
      late final ByteData pixels;
      await t.runAsync(() async {
        final boundary =
            page.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        pixels = (await image.toByteData())!;
        image.dispose();
      });
      int redAt(double y) => pixels.getUint8((y.floor() * 412 + 100) * 4);
      expect(redAt(foot - 40), 255);
      expect(redAt(foot - 2), lessThan(100));
    });

    testWidgets('a page keeps what is typed on it as a book starts and is '
        'closed', (t) async {
      await phone(
        t,
        Scaffold(
          body: FloatingPlayer(kit: kit, child: const TextField()),
        ),
      );
      await t.enterText(find.byType(TextField), 'whale');
      await loaded(t, snapshot: snapshotOf(playing: false));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('fade-above-player')), findsOneWidget);
      expect(find.text('whale'), findsOneWidget);
      await t.fling(find.byType(MiniPlayer), const Offset(-250, 0), 1500);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('fade-above-player')), findsNothing);
      expect(find.text('whale'), findsOneWidget);
    });
  });

  group('closing the mini player', () {
    Finder card() => find.descendant(
      of: find.byType(MiniPlayer),
      matching: find.byType(FloatingControl),
    );

    Future<void> mini(
      WidgetTester t, {
      bool playing = false,
      bool buffering = false,
      String? title,
    }) async {
      await t.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            theme: buildTheme(const ColorScheme.light()),
            home: Scaffold(body: MiniPlayer(kit: kit)),
          ),
        ),
      );
      addTearDown(() => t.pumpWidget(const SizedBox()));
      await loaded(
        t,
        snapshot: {
          ...snapshotOf(playing: playing),
          'buffering': buffering,
          'title': ?title,
        },
      );
      backend.calls.clear();
    }

    for (final (side, way) in [('left', -250.0), ('right', 250.0)]) {
      testWidgets('a swipe to the $side closes a paused book', (t) async {
        await mini(t);
        await t.timedDrag(card(), Offset(way, 0), const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(backend.methods, contains('close'));
        expect(kit.player.hasItem, isFalse);
        expect(card(), findsNothing);
      });
    }

    testWidgets('a quick flick closes a paused book', (t) async {
      await mini(t);
      await t.fling(card(), const Offset(-90, 0), 1500);
      await t.pumpAndSettle();
      expect(backend.methods, contains('close'));
    });

    testWidgets('and a book that stopped at an error', (t) async {
      await mini(t);
      await loaded(
        t,
        snapshot: {...snapshotOf(playing: false), 'error': 'network'},
      );
      await t.fling(card(), const Offset(250, 0), 1500);
      await t.pumpAndSettle();
      expect(backend.methods, contains('close'));
    });

    testWidgets('a short, slow drag springs back, and a tap still opens the '
        'full player', (t) async {
      await mini(t);
      final home = t.getRect(card());
      final g = await t.startGesture(home.center);
      await g.moveBy(const Offset(-30, 0));
      await g.moveBy(const Offset(-30, 0));
      await t.pump(const Duration(seconds: 1));
      // under the finger while it is held
      expect(t.getRect(card()).left, lessThan(home.left - 25));
      await g.up();
      await t.pumpAndSettle();
      expect(t.getRect(card()), home);
      expect(backend.methods, isNot(contains('close')));
      await t.tap(find.text('Yuval Noah Harari'));
      await t.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsOneWidget);
    });

    for (final (what, playing, buffering) in [
      ('playing', true, false),
      ('buffering', false, true),
    ]) {
      testWidgets('a swipe on a $what book is resisted, shaken off and closes '
          'nothing', (t) async {
        await mini(t, playing: playing, buffering: buffering);
        final home = t.getRect(card());
        final g = await t.startGesture(home.center);
        for (var i = 0; i < 6; i++) {
          await g.moveBy(const Offset(-40, 0));
        }
        await t.pump();
        final held = t.getRect(card()).left - home.left;
        expect(held, inInclusiveRange(-32, -8));
        await g.up();
        final seen = <double>[];
        for (var i = 0; i < 60; i++) {
          await t.pump(const Duration(milliseconds: 16));
          seen.add(t.getRect(card()).left - home.left);
        }
        // past its place to the other side and back again: a shake
        expect(seen.any((x) => x > 2), isTrue, reason: '$seen');
        expect(seen.last, closeTo(0, 0.5));
        expect(backend.methods, isNot(contains('close')));
        expect(kit.player.hasItem, isTrue);
        expect(find.byType(SnackBar), findsNothing);
      });
    }

    testWidgets('a swipe closes it wherever it starts, and presses nothing', (
      t,
    ) async {
      await mini(t, title: 'A title far too long for the line it is given');
      for (final (name, from) in [
        ('the title', find.byType(AbsMarquee)),
        ('the cover', find.byKey(const ValueKey('mini-cover'))),
        ('the bar', find.byType(AbsBar)),
        ('play', find.byTooltip('Play')),
        ('jump back', find.byTooltip('Jump back')),
        ('jump forward', find.byTooltip('Jump forward')),
      ]) {
        await loaded(
          t,
          snapshot: {
            ...snapshotOf(playing: false),
            'title': 'A title far too long for the line it is given',
          },
        );
        backend.calls.clear();
        // the title's own scrolling under way
        await t.pump(const Duration(milliseconds: 1500));
        await t.fling(from, const Offset(-200, 0), 1500);
        await t.pumpAndSettle();
        expect(backend.methods, ['close'], reason: 'from $name');
      }
    });

    testWidgets('the jump and play buttons still work', (t) async {
      await mini(t);
      await t.tap(find.byTooltip('Jump back'));
      await t.tap(find.byTooltip('Jump forward'));
      await t.tap(find.byTooltip('Play'));
      expect(backend.methods, ['jump', 'jump', 'resume']);
    });

    bool offersClose(WidgetTester t) {
      final data = t
          .getSemantics(find.text('Yuval Noah Harari'))
          .getSemanticsData();
      final named = [
        for (final id in data.customSemanticsActionIds ?? <int>[])
          CustomSemanticsAction.getAction(id)!.label,
      ].contains('Close the player');
      expect(data.hasAction(SemanticsAction.dismiss), named);
      return named;
    }

    testWidgets('a screen reader can close a paused book', (t) async {
      final handle = t.ensureSemantics();
      await mini(t);
      expect(offersClose(t), isTrue);
      final node = t.getSemantics(find.text('Yuval Noah Harari'));
      node.owner!.performAction(node.id, SemanticsAction.dismiss);
      await t.pumpAndSettle();
      expect(backend.methods, contains('close'));
      handle.dispose();
    });

    testWidgets('a screen reader is not offered it while the book plays', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await mini(t, playing: true);
      expect(offersClose(t), isFalse);
      await loaded(t, snapshot: snapshotOf(playing: false));
      expect(offersClose(t), isTrue);
      handle.dispose();
    });

    testWidgets('a book played again brings the player back', (t) async {
      await mini(t);
      await t.fling(card(), const Offset(-250, 0), 1500);
      await t.pumpAndSettle();
      expect(find.text('Sapiens | One'), findsNothing);
      await loaded(t);
      expect(find.text('Sapiens | One'), findsOneWidget);
      // in its place, not where the swipe left it
      expect(t.getRect(card()).left, 0);
    });
  });

  group('the page above the player', () {
    Future<void> inPage(WidgetTester t, {required bool withBook}) async {
      await t.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            home: Scaffold(
              body: FloatingPlayer(
                kit: kit,
                // a list that keeps its own bottom padding, as the library's does for its floating button
                child: ListView(
                  key: const ValueKey('list'),
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    for (var i = 0; i < 40; i++)
                      SizedBox(height: 60, child: Text('row $i')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      addTearDown(() => t.pumpWidget(const SizedBox()));
      if (withBook) await loaded(t);
      await t.pumpAndSettle();
    }

    testWidgets('with a book loaded the page ends where the player starts, and '
        'the last row scrolls clear above it', (t) async {
      await inPage(t, withBook: true);
      final playerTop = t.getTopLeft(find.byType(MiniPlayer)).dy;
      expect(
        t.getRect(find.byKey(const ValueKey('list'))).bottom,
        lessThanOrEqualTo(playerTop),
      );
      await t.drag(find.byKey(const ValueKey('list')), const Offset(0, -9000));
      await t.pumpAndSettle();
      expect(
        t.getRect(find.text('row 39')).bottom,
        lessThanOrEqualTo(playerTop),
      );
    });

    testWidgets('with no book nothing changes: the page is as tall as before', (
      t,
    ) async {
      await inPage(t, withBook: false);
      expect(t.getRect(find.byKey(const ValueKey('list'))).bottom, 800);
    });

    testWidgets('closing the player gives the space back', (t) async {
      await inPage(t, withBook: true);
      await loaded(t, snapshot: snapshotOf(playing: false));
      await t.pumpAndSettle();
      expect(
        t.getRect(find.byKey(const ValueKey('list'))).bottom,
        lessThan(800),
      );
      await t.fling(find.byType(MiniPlayer), const Offset(-250, 0), 1500);
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(const ValueKey('list'))).bottom, 800);
    });
  });

  group('where you are in a book', () {
    testWidgets('a long press on Home offers Resume, Remove and Reset', (
      t,
    ) async {
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      await t.longPress(find.text('Sapiens'));
      await t.pumpAndSettle();
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('Remove from currently playing'), findsOneWidget);
      expect(find.text('Reset progress'), findsOneWidget);
    });

    testWidgets('Remove takes it off Continue listening on the server', (
      t,
    ) async {
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      await t.longPress(find.text('Sapiens'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove from currently playing'));
      await t.pumpAndSettle();
      expect(server.hiddenFromContinue, isTrue);
      expect(server.progressReset, isFalse);
      // the shelf is read again, and the book is not on it
      expect(find.text('Sapiens'), findsNothing);
    });

    testWidgets('Reset asks first, then deletes the progress', (t) async {
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      await t.longPress(find.text('Sapiens'));
      await t.pumpAndSettle();
      await t.tap(find.text('Reset progress'));
      await t.pumpAndSettle();
      expect(server.progressReset, isFalse, reason: 'it asks first');
      await t.tap(find.widgetWithText(FilledButton, 'Reset progress'));
      await t.pumpAndSettle();
      expect(server.progressReset, isTrue);
      expect(find.text('Sapiens'), findsNothing);
    });

    testWidgets('the book page has the same two in its menu', (t) async {
      await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<Object>));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove from currently playing'));
      await t.pumpAndSettle();
      expect(server.hiddenFromContinue, isTrue);
    });

    testWidgets('the chapters say where they start and how long they are', (
      t,
    ) async {
      await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
      await t.pumpAndSettle();
      expect(find.textContaining('Start 0:00 · Length'), findsWidgets);
    });

    testWidgets('the history lists the sessions the server keeps', (t) async {
      await show(t, HistoryScreen(kit: kit));
      await t.pumpAndSettle();
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.textContaining('25:00 listened'), findsOneWidget);
    });
  });

  group('Home', () {
    testWidgets('Continue listening shows what is in progress and opens it', (
      t,
    ) async {
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      expect(find.text('CONTINUE LISTENING'), findsOneWidget);
      expect(find.text('Sapiens'), findsOneWidget);
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      expect(find.text('Resume at 0:30'), findsOneWidget);
    });

    testWidgets('a poster the phone has is drawn from disk', (t) async {
      backend.posterMap = {'li-1': '/data/li-1/cover.jpg'};
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      backend.pushDownloads(const []);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
      final image = t.widget<Image>(find.byType(Image).first);
      expect((image.image as ResizeImage).imageProvider, isA<FileImage>());
    });

    testWidgets('is nothing when signed out', (t) async {
      await disconnectAbs(tippani, kit.abs);
      await show(t, Scaffold(body: ContinueListeningRow(kit: kit)));
      await t.pumpAndSettle();
      expect(find.text('CONTINUE LISTENING'), findsNothing);
    });

    testWidgets(
      'its heading is drawn and spaced as the other headings on Home',
      (t) async {
        t.view.physicalSize = const Size(412, 1600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        SharedPreferences.setMockInitialValues({});
        final controller = AppController(
          SettingsStore(
            await SharedPreferences.getInstance(),
            MemoryTokenVault(),
          ),
        );
        final lib = MemoryLibrary();
        await lib.addQuote(const QuoteDraft(text: 'Kept.', favorite: true));
        await show(
          t,
          Theme(
            // the app's own theme: its cards have no margin of their own
            data: buildTheme(const ColorScheme.light()),
            child: Scaffold(
              body: DashboardScreen(
                store: lib,
                quiz: FakeQuiz(),
                controller: controller,
                picker: const SystemBackupPicker(),
                listen: kit,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        TextStyle style(String words) =>
            t.widget<Text>(find.text(words)).style!;
        expect(style('CONTINUE LISTENING'), style('FAVOURITES'));
        // the same room over each heading: under the count tiles, and under the Shuffle button
        double above(String words, Finder over) =>
            t.getRect(find.text(words)).top - t.getRect(over).bottom;
        Finder around(Finder of, Type type) =>
            find.ancestor(of: of, matching: find.byType(type)).first;
        expect(
          above(
            'CONTINUE LISTENING',
            around(find.text('books · 0 quotes'), SurfaceCard),
          ),
          closeTo(22, 2),
        );
        expect(
          above(
            'FAVOURITES',
            find.ancestor(
              of: find.text('Shuffle'),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          ),
          closeTo(22, 2),
        );
        // and the same room under each, down to what it heads
        double under(String words, Finder what) =>
            t.getRect(what).top - t.getRect(find.text(words)).bottom;
        final card = find
            .descendant(
              of: around(find.text('Kept.'), SurfaceCard),
              matching: find.byType(Material),
            )
            .first;
        expect(
          under('CONTINUE LISTENING', find.byType(AbsCover)),
          closeTo(under('FAVOURITES', card), 1),
        );
      },
    );
  });

  group('browsing the library', () {
    testWidgets('lists the books with their progress and opens one', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      await t.pumpAndSettle();
      // the Continue tab shows what is in progress
      expect(find.text('Sapiens'), findsOneWidget);
      await t.tap(find.text('All books'));
      await t.pumpAndSettle();
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.text('Yuval Noah Harari'), findsOneWidget);
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      // the book page
      expect(find.text('Resume at 0:30'), findsOneWidget);
      expect(find.text('Derek Perkins'), findsOneWidget);
      expect(find.text('2 chapters'), findsOneWidget);
    });

    testWidgets(
      'Play starts the book where the server left it and opens the player',
      (t) async {
        await show(t, AbsBrowseScreen(kit: kit));
        await t.pumpAndSettle();
        await t.tap(find.text('Sapiens'));
        await t.pumpAndSettle();
        await t.tap(find.text('Resume at 0:30'));
        await t.pumpAndSettle();
        final play = backend.calls.firstWhere((c) => c.$1 == 'play');
        expect(play.$2!['itemId'], 'li-1');
        // no start given: the native side uses the server's own position
        expect(play.$2!.containsKey('startSeconds'), isFalse);
      },
    );

    testWidgets('a chapter starts the book from its start', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      await t.pumpAndSettle();
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Two'));
      await t.tap(find.text('Two'));
      await t.pumpAndSettle();
      final play = backend.calls.firstWhere((c) => c.$1 == 'play');
      expect(play.$2!['startSeconds'], 600.5);
    });

    testWidgets('search finds a title and says when there is none', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      await t.pumpAndSettle();
      await t.tap(find.text('All books'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'sapi');
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Sapiens'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'zzz');
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Nothing found.'), findsOneWidget);
    });

    testWidgets('the series tab lists series and their books', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      await t.pumpAndSettle();
      await t.tap(find.text('Series'));
      await t.pumpAndSettle();
      expect(find.text('Sapiens cycle'), findsOneWidget);
      await t.tap(find.text('Sapiens cycle'));
      await t.pumpAndSettle();
      expect(find.text('Sapiens'), findsOneWidget);
    });

    testWidgets('a signed-out account is told to sign in again', (t) async {
      await disconnectAbs(tippani, kit.abs);
      await show(t, AbsBrowseScreen(kit: kit));
      await t.pumpAndSettle();
      expect(find.textContaining('Sign in again'), findsOneWidget);
    });
  });
}
