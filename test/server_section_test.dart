import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/screens/admin_jobs_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';

import 'support/server_link.dart';
import 'support/fake_server.dart';
import 'support/memory_library.dart';

Future<(AppController, FakeServer)> open(
  WidgetTester tester, {
  String? url,
  bool pair = false,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'server_url': ?url});
  final server = FakeServer();
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final c = AppController(store, clientFactory: server.factory);
  await c.load();
  if (pair) await c.pair('ABCD2345', 'My phone');
  await tester.pumpWidget(
    TippaniApp(
      controller: c,
      harness: Harness.fake(store, controller: c, library: MemoryLibrary()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Settings'),
    ),
  );
  await tester.pumpAndSettle();
  return (c, server);
}

Finder inBar(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

Future<void> openGroup(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'the bar has Boards and Settings, and no tab of its own for the server',
    (tester) async {
      await open(tester);
      expect(inBar('Boards'), findsOneWidget);
      expect(inBar('Settings'), findsOneWidget);
      expect(inBar('Server'), findsNothing);
    },
  );

  testWidgets(
    'Settings opens on the connection and a few groups, and each group holds its own rows',
    (tester) async {
      await open(tester);
      expect(find.text('Connect to your server'), findsOneWidget);
      expect(find.text('Not connected to a server yet.'), findsOneWidget);
      for (final group in ['Look', 'About and updates']) {
        expect(find.text(group), findsOneWidget, reason: group);
      }
      expect(find.text('App colours'), findsNothing);
      await openGroup(tester, 'Look');
      expect(find.text('App colours'), findsOneWidget);
    },
  );

  testWidgets(
    'what the account keeps on the server is under Preferences, not on the first screen',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      final server = FakeServer();
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store, clientFactory: server.factory);
      await c.load();
      await c.pair('ABCD2345', 'My phone');
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(
            store,
            controller: c,
            library: MemoryLibrary(),
            prefs: PairedPreferences(c, store),
            account: PairedAccount(c),
            contextRules: PairedContextRules(c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(inBar('Settings'));
      await tester.pumpAndSettle();
      final kept = [
        'Account',
        'Language',
        'Text and quotes',
        'Colours',
        'Sections',
        'Daily review',
        'Context around a quote',
      ];
      for (final entry in kept) {
        expect(
          find.text(entry),
          findsNothing,
          reason: '$entry is a level down',
        );
      }
      await openGroup(tester, 'Preferences');
      for (final entry in kept) {
        expect(
          find.text(entry),
          findsOneWidget,
          reason: '$entry in Preferences',
        );
      }
      // what the app is made of is how it looks: it is beside the app's colours, not among the preferences
      expect(find.text('Materials'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openGroup(tester, 'Look');
      expect(find.text('App colours'), findsOneWidget);
      expect(find.text('Materials'), findsOneWidget);
    },
  );

  testWidgets(
    'a phone with no pairing still has its preferences, and Settings says when it shows the phone\'s copy',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final server = FakeServer();
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store, clientFactory: server.factory);
      await c.load();
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(
            store,
            controller: c,
            library: MemoryLibrary(),
            prefs: PairedPreferences(c, store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(inBar('Settings'));
      await tester.pumpAndSettle();
      await openGroup(tester, 'Preferences');
      expect(find.text('Colours'), findsOneWidget);
      expect(find.text('Daily review'), findsOneWidget);
      expect(
        find.text('Account'),
        findsNothing,
        reason: 'there is no account to show',
      );
      expect(brokenLink, findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      c.offline.servedFrom.value = DateTime.utc(2026, 11, 13);
      await tester.pump();
      await tester.pump();
      // no banner in the screen: the words are said once, by the toast, and the Settings tab wears the mark
      expect(
        find.textContaining('Showing what this phone last saw'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('Showing what this phone last saw'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.bySemanticsLabel(RegExp('Server not reachable')),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a screen opened over the tabs wears the broken-link mark too, and pressing it says what the phone is showing',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final server = FakeServer();
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store, clientFactory: server.factory);
      await c.load();
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(
            store,
            controller: c,
            library: MemoryLibrary(),
            prefs: PairedPreferences(c, store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(inBar('Settings'));
      await tester.pumpAndSettle();
      await openGroup(tester, 'Preferences');
      await tester.tap(find.text('Colours'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: brokenLink),
        findsNothing,
        reason: 'the server answers',
      );

      c.offline.markRefused(DateTime.utc(2026, 11, 13), 'out of sorts');
      await tester.pump();
      await tester.pump();
      ScaffoldMessenger.of(tester.element(find.byType(AppBar)))
          .clearSnackBars();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: brokenLink),
        findsOneWidget,
      );
      await linkSays(
        tester,
        'The server did not accept the refresh: out of sorts',
        also: '13 November 2026',
        not: 'cannot be reached',
      );

      c.offline.markFresh();
      await tester.pumpAndSettle();
      expect(brokenLink, findsNothing);
    },
  );

  testWidgets(
    'with an address set, the section says whether the server answers, and Check again asks',
    (tester) async {
      final (_, server) = await open(tester, url: 'https://q.example.org');
      expect(find.text('Server'), findsWidgets);
      expect(find.textContaining('https://q.example.org'), findsOneWidget);
      // an unpaired phone is told the server answers, and that it is not paired yet, not "Connected" (issue #253)
      expect(find.textContaining('3.6.2 answers here'), findsOneWidget);
      final before = server.paths.where((p) => p == 'GET /capabilities').length;
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(
        server.paths.where((p) => p == 'GET /capabilities').length,
        greaterThan(before),
      );
    },
  );

  testWidgets(
    'a phone that has an address but is not paired is offered pairing, right there',
    (tester) async {
      await open(tester, url: 'https://q.example.org');
      expect(find.text('Pair this phone'), findsOneWidget);
      expect(find.text('Paired devices'), findsNothing);
    },
  );

  testWidgets(
    'a paired phone shows who it is paired as, and the things that need the server',
    (tester) async {
      await open(tester, url: 'https://q.example.org', pair: true);
      await openGroup(tester, 'Servers and sync');
      expect(find.text('Paired devices'), findsOneWidget);
      expect(find.textContaining('Paired as'), findsOneWidget);
      expect(find.text('Pair this phone'), findsNothing);
    },
  );

  testWidgets('a phone the server unpaired says so in the section', (
    tester,
  ) async {
    final (c, server) = await open(
      tester,
      url: 'https://q.example.org',
      pair: true,
    );
    server.tokenValid = false;
    await c.loadAccount();
    await c.refresh();
    await tester.pumpAndSettle();
    await c
        .withClient((client) => client.getJson('/auth/me'))
        .catchError((_) => null);
    await tester.pumpAndSettle();
    expect(
      find.text('This phone was unpaired from the server'),
      findsOneWidget,
    );
  });

  Future<(AppController, FakeServer)> openPaired(
    WidgetTester tester, {
    required bool admin,
  }) async {
    tester.view.physicalSize = const Size(800, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer(admin: admin);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await tester.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          admin: PairedAdminService(c),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    return (c, server);
  }

  testWidgets('a reader who is not an administrator has Jobs under Library', (
    tester,
  ) async {
    final (c, _) = await openPaired(tester, admin: false);
    expect(c.isAdmin, isFalse);
    expect(find.text('Administration'), findsNothing);
    await openGroup(tester, 'Library');
    expect(find.text('Jobs'), findsOneWidget);
    await tester.tap(find.text('Jobs'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminJobsScreen), findsOneWidget);
  });

  testWidgets(
    'an administrator reaches Jobs through Server administration, not twice, '
    'and the row is named for the page it opens',
    (tester) async {
      final (c, _) = await openPaired(tester, admin: true);
      expect(c.isAdmin, isTrue);
      await openGroup(tester, 'Library');
      expect(find.text('Jobs'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openGroup(tester, 'Administration');
      await tester.tap(find.text('Server administration'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Server administration'),
        ),
        findsOneWidget,
      );
      expect(find.text('Jobs'), findsOneWidget);
    },
  );

  // What each Settings group and the rows on its page are drawn with, as a person sees them: the row's title and its
  // leading glyph, and whether it shows the chevron that says "this opens a page".
  const groups = [
    'Library',
    'Servers and sync',
    'Preferences',
    'Audiobooks and voice',
    'Look',
    'Administration',
    'About and updates',
  ];
  List<(String, IconData?, bool)> rowsOnScreen(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(
      find.descendant(
        of: find.byType(Scaffold).last,
        matching: find.byType(ListTile),
      ),
    ))
      if (tile.title is Text)
        (
          (tile.title! as Text).data ?? '',
          tile.leading is Icon ? (tile.leading! as Icon).icon : null,
          tile.trailing is Icon &&
                  (tile.trailing! as Icon).icon == Ti.chevronRight ||
              tile.trailing is Row &&
                  (tile.trailing! as Row).children.any(
                    (w) => w is Icon && w.icon == Ti.chevronRight,
                  ),
        ),
  ];

  testWidgets(
    'an unpaired phone\'s Servers and sync page says what pairing would bring',
    (tester) async {
      await open(tester, url: 'https://q.example.org');
      await openGroup(tester, 'Servers and sync');
      expect(find.text('Forget this server'), findsOneWidget);
      expect(
        find.textContaining('Pair this phone to keep it in step'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'every Settings row that opens a page shows the chevron, as the hub rows do',
    (tester) async {
      await openPaired(tester, admin: true);
      // a page underneath is offstage, so it is counted with skipOffstage off
      int pagesOpen() =>
          find.byType(Scaffold, skipOffstage: false).evaluate().length;
      final bare = <String>[];
      for (final group in groups) {
        if (find.text(group).evaluate().isEmpty) continue;
        await openGroup(tester, group);
        for (final (title, _, chevron) in rowsOnScreen(tester)) {
          if (chevron || title.isEmpty) continue;
          final pages = pagesOpen();
          final row = find.widgetWithText(ListTile, title).first;
          await tester.ensureVisible(row);
          await tester.tap(row, warnIfMissed: false);
          await tester.pumpAndSettle();
          if (pagesOpen() > pages) bare.add(title);
          // back out of whatever the press opened, a page or a question
          while (pagesOpen() > pages ||
              find.byType(Dialog).evaluate().isNotEmpty ||
              find.byType(BottomSheet).evaluate().isNotEmpty) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(bare, isEmpty);
    },
  );

  testWidgets('no glyph stands for two different places in Settings', (
    tester,
  ) async {
    await openPaired(tester, admin: true);
    final owner = <IconData, String>{};
    final clashes = <String>[];
    void claim(String where, String title, IconData? glyph) {
      if (glyph == null) return;
      final had = owner[glyph];
      if (had != null && had != title) clashes.add('$had / $title ($where)');
      owner.putIfAbsent(glyph, () => title);
    }

    final hub = rowsOnScreen(tester);
    for (final (title, glyph, _) in hub) {
      claim('hub', title, glyph);
    }
    for (final group in groups) {
      if (find.text(group).evaluate().isEmpty) continue;
      final own = hub.firstWhere((r) => r.$1 == group).$2;
      await openGroup(tester, group);
      for (final (title, glyph, _) in rowsOnScreen(tester)) {
        // a row on a group's own page may wear the group's glyph: it is the same place
        if (glyph == own) continue;
        claim(group, title, glyph);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(clashes, isEmpty);
  });

  group('the Server row says a failure as a failure', () {
    Color? colourOf(WidgetTester tester, String words) {
      // the Server row's own words, not the toast that may say the same over the screen
      final rich = tester.widget<RichText>(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText().contains(words),
          ),
        ),
      );
      Color? found;
      rich.text.visitChildren((span) {
        if (span is TextSpan && (span.text ?? '').contains(words)) {
          found = span.style?.color;
          return false;
        }
        return true;
      });
      return found;
    }

    testWidgets('a server that cannot be reached wears the warning mark and '
        'the danger colour, not the healthy line\'s', (tester) async {
      final (c, server) = await open(tester, url: 'https://q.example.org');
      expect(find.byIcon(Ti.server), findsOneWidget);
      server.unreachable = true;
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      final red = Theme.of(tester.element(find.text('Try again')))
          .colorScheme
          .error;
      expect(find.byIcon(Ti.server), findsNothing);
      expect(tester.widget<Icon>(find.byIcon(Ti.alertTriangle)).color, red);
      expect(colourOf(tester, 'Could not reach that address'), red);
      // the card carries its own Try again, so the row that says the same is gone
      expect(find.text('Check again'), findsNothing);
    });

    testWidgets('a server that answers but turns the reads down does not say '
        'only "Connected"', (tester) async {
      final (c, _) = await open(tester, url: 'https://q.example.org');
      c.offline.markRefused(DateTime.utc(2026, 11, 13), 'broken');
      await tester.pump();
      await tester.pump();
      final red = Theme.of(tester.element(find.text('Try again')))
          .colorScheme
          .error;
      expect(colourOf(tester, 'did not accept the refresh: broken'), red);
      expect(tester.widget<Icon>(find.byIcon(Ti.alertTriangle)).color, red);
    });
  });
}
