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
      expect(find.textContaining('Connected'), findsOneWidget);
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
    'an administrator reaches Jobs through Run the server, not twice',
    (tester) async {
      final (c, _) = await openPaired(tester, admin: true);
      expect(c.isAdmin, isTrue);
      await openGroup(tester, 'Library');
      expect(find.text('Jobs'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openGroup(tester, 'Administration');
      expect(find.text('Run the server'), findsOneWidget);
    },
  );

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
      final red = Theme.of(tester.element(find.text('Check again')))
          .colorScheme
          .error;
      expect(find.byIcon(Ti.server), findsNothing);
      expect(tester.widget<Icon>(find.byIcon(Ti.alertTriangle)).color, red);
      expect(colourOf(tester, 'Could not reach that address'), red);
    });

    testWidgets('a server that answers but turns the reads down does not say '
        'only "Connected"', (tester) async {
      final (c, _) = await open(tester, url: 'https://q.example.org');
      c.offline.markRefused(DateTime.utc(2026, 11, 13), 'broken');
      await tester.pump();
      await tester.pump();
      final red = Theme.of(tester.element(find.text('Check again')))
          .colorScheme
          .error;
      expect(colourOf(tester, 'did not accept the refresh: broken'), red);
      expect(tester.widget<Icon>(find.byIcon(Ti.alertTriangle)).color, red);
    });
  });
}
