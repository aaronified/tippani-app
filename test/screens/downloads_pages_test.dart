// What a reader sees on the Downloads lists, the audiobook page, the browser, the history and the Listening settings.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/abs_book_screen.dart';
import 'package:tippani/screens/listen/abs_browse_screen.dart';
import 'package:tippani/screens/listen/abs_cover.dart';
import 'package:tippani/screens/downloads_tab.dart';
import 'package:tippani/screens/listen/history_screen.dart';
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/material_surface.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';

const title = 'Sapiens';

Map<String, Object?> dl(String state, {String? error}) => {
  'itemId': 'li-1',
  'title': title,
  'author': 'Yuval Noah Harari',
  'state': state,
  'bytesDone': 50,
  'bytesTotal': 100,
  'tracks': 1,
  'error': error,
};

void main() {
  late FakeAbs server;
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAbs();
    backend = FakeListenBackend();
    final abs = (await connectedAbs(server, account: 'phone')).account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
    backend.calls.clear();
  });

  /// A small phone, where what is out of sight is out of sight.
  Future<void> show(
    WidgetTester t,
    Widget screen, {
    Size size = const Size(360, 640),
    double scale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(home: screen),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> downloads(WidgetTester t, List<Object?> list) async {
    backend.pushDownloads(list);
    await t.pump();
    await t.pump();
  }

  Color errorColour(WidgetTester t) =>
      Theme.of(t.element(find.byType(Scaffold).first)).colorScheme.error;

  /// The colour the words are painted in.
  Color? painted(WidgetTester t, Finder words) => t
      .renderObject<RenderParagraph>(
        find.descendant(of: words, matching: find.byType(RichText)),
      )
      .text
      .style
      ?.color;

  Finder inBar(String words) =>
      find.descendant(of: find.byType(ShellAppBar), matching: find.text(words));

  Finder onCard(Finder what) =>
      find.ancestor(of: what, matching: find.byType(SurfaceCard));

  group('a download that waits or failed', () {
    testWidgets('waiting for Wi-Fi is a wait, not an error, and is stopped '
        'like any other download that has not finished', (t) async {
      await show(t, DownloadsTab(kit: kit));
      await downloads(t, [dl('paused', error: 'wifi')]);
      final words = find.textContaining('Waiting for Wi-Fi');
      expect(painted(t, words), isNot(errorColour(t)));
      expect(find.byTooltip('Delete download'), findsNothing);
      await t.ensureVisible(find.byTooltip('Stop the download'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Stop the download'));
      await t.pumpAndSettle();
      await t.tap(find.text('Stop and remove'));
      await t.pumpAndSettle();
      expect(backend.methods.last, 'cancelDownload');
    });

    testWidgets('waiting for Wi-Fi leads to the switch it names', (t) async {
      await show(t, DownloadsTab(kit: kit));
      await downloads(t, [dl('paused', error: 'wifi')]);
      expect(find.text('Try again'), findsNothing);
      await t.ensureVisible(find.text('Listening settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Listening settings'));
      await t.pumpAndSettle();
      expect(find.text('Wi-Fi only').hitTestable(), findsOneWidget);
    });

    testWidgets('a full phone can be tried again, and leads to the storage '
        'limit', (t) async {
      await show(t, DownloadsTab(kit: kit));
      await downloads(t, [dl('failed', error: 'storage')]);
      await t.ensureVisible(find.text('Try again'));
      await t.pumpAndSettle();
      await t.tap(find.text('Try again'));
      expect(backend.methods.last, 'download');
      await t.ensureVisible(find.text('Listening settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Listening settings'));
      await t.pumpAndSettle();
      expect(find.text('Storage limit').hitTestable(), findsOneWidget);
    });

    testWidgets('a lost server can be tried again, and names no setting', (
      t,
    ) async {
      await show(t, DownloadsTab(kit: kit));
      await downloads(t, [dl('failed', error: 'network')]);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Listening settings'), findsNothing);
    });

    testWidgets('the book page says it waits, and keeps stopping apart from '
        'the words', (t) async {
      await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
      await downloads(t, [dl('paused', error: 'wifi')]);
      expect(find.textContaining('Downloading'), findsNothing);
      final words = find.textContaining('Waiting for Wi-Fi');
      expect(painted(t, words), isNot(errorColour(t)));
      expect(find.text('Listening settings'), findsOneWidget);
      expect(find.text('Stop the download'), findsOneWidget);
    });
  });

  group('rows', () {
    testWidgets('a download is a card, and its picture starts where the total '
        'over it does', (t) async {
      await show(t, DownloadsTab(kit: kit));
      await downloads(t, [dl('done')]);
      expect(onCard(find.text(title)), findsOneWidget);
      expect(
        t.getTopLeft(find.byType(AbsCover)).dx,
        t.getTopLeft(find.textContaining('Total on this phone')).dx,
      );
    });

    testWidgets(
      'a listening session is a card, dated as the app writes a day',
      (t) async {
        await show(t, HistoryScreen(kit: kit));
        expect(onCard(find.text(title)), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'1[45] November 2023')),
          findsOneWidget,
        );
        expect(find.textContaining('Nov 1'), findsNothing);
      },
    );

    testWidgets('a book and a series in the browser are cards', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      expect(onCard(find.text(title)), findsOneWidget);
      await t.tap(find.text('All books'));
      await t.pumpAndSettle();
      expect(onCard(find.text(title)), findsOneWidget);
      await t.tap(find.text('Series'));
      await t.pumpAndSettle();
      expect(onCard(find.text('Sapiens cycle')), findsOneWidget);
    });
  });

  group('the book page', () {
    setUp(() {
      (server.book['media']! as Map<String, Object?>)['chapters'] = [
        for (var i = 0; i < 40; i++)
          {
            'id': i,
            'title': 'Part ${i + 1}',
            'start': i * 10,
            'end': i * 10 + 10,
          },
      ];
    });

    testWidgets('names the book in the bar once the heading has scrolled '
        'away, and not before', (t) async {
      await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
      expect(inBar(title), findsNothing);
      expect(find.text(title), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, -2000));
      await t.pumpAndSettle();
      expect(inBar(title).hitTestable(), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, 3000));
      await t.pumpAndSettle();
      expect(inBar(title), findsNothing);
    });
  });

  group('the Audiobookshelf browser', () {
    testWidgets('holds its tabs inside the top bar', (t) async {
      await show(t, AbsBrowseScreen(kit: kit));
      for (final tab in ['Continue', 'All books', 'Series']) {
        expect(inBar(tab), findsOneWidget, reason: tab);
      }
    });

    testWidgets('keeps each tab\'s name whole at large text on a small phone', (
      t,
    ) async {
      await show(t, AbsBrowseScreen(kit: kit), scale: 1.5);
      for (final tab in ['Continue', 'All books', 'Series']) {
        final words = t.renderObject<RenderParagraph>(
          find.descendant(of: find.text(tab), matching: find.byType(RichText)),
        );
        expect(
          words.size.width,
          greaterThanOrEqualTo(words.getMaxIntrinsicWidth(double.infinity)),
          reason: tab,
        );
      }
    });
  });

  group('Listening settings', () {
    testWidgets('heads its groups in spaced capitals', (t) async {
      await show(
        t,
        ListenSettingsScreen(kit: kit),
        size: const Size(412, 2400),
      );
      for (final heading in [
        'PLAYER',
        'IN THE CAR (ANDROID AUTO)',
        'DOWNLOADS',
      ]) {
        final words = t.widget<Text>(find.text(heading));
        expect(words.style?.letterSpacing, greaterThan(0), reason: heading);
      }
    });

    testWidgets('says the seek bar\'s value first, and the help about the '
        'other one on a line of its own', (t) async {
      await show(
        t,
        ListenSettingsScreen(kit: kit),
        size: const Size(412, 2400),
      );
      final value = find.text('This chapter');
      final help = find.textContaining('Whole book follows the book');
      expect(value, findsOneWidget);
      expect(help, findsOneWidget);
      expect(
        t.getRect(help).top,
        greaterThanOrEqualTo(t.getRect(value).bottom),
      );
    });
  });
}
