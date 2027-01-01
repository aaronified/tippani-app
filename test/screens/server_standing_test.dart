import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/gateway_abs_client.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/settings_nav.dart';
import '../support/fake_listen.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';

// ONE ANSWER FOR WHERE THE PHONE STANDS WITH ITS SERVER (issue #253, F-020, ADR-0123): not paired, connected, the
// server lacking what a row opens, the app too old for the server, and the link lost outranking all of it. The reader
// opens Settings and reads the server card, opens Servers and sync and Administration and presses the rows, and opens
// Audiobooks and voice. The fake server is the world: its version, its features and its `min_app_version`.
//
// Setup pairs the phone through the controller (the pairing form is not under test) and sets the fake's version,
// features and `min_app_version`, which is the world, not the journey. The Audiobooks page is given an Audiobookshelf
// account whose gateway asks the paired server's own answer, as the app's does.

const _outdated =
    'Tippani 3.6.2. Parts of this app need 3.19 or newer: update the server.';

void main() {
  late FakeServer server;

  /// The app on a phone paired before (or, with [pair] false, only pointed at the server), over a server [world]
  /// shapes, opened on Settings.
  Future<AppController> open(
    WidgetTester t, {
    void Function(FakeServer s)? world,
    bool pair = true,
    bool admin = false,
  }) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer(admin: admin);
    world?.call(server);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    if (pair) await c.pair('ABCD2345', 'My phone');
    final player = ListenController(FakeListenBackend());
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    final abs = AbsAccount(
      account: () => 'phone',
      gateway: AbsGateway(
        run: <T>(Future<T> Function(ApiClient c) run) async =>
            (await c.withClient(run)) as T,
        capabilities: () => c.check?.capabilities,
      ),
    );
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          listen: ListenKit(abs: abs, player: player, prefs: prefs),
          koreader: PairedKoreader(c),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await t.pumpAndSettle();
    return c;
  }

  Future<void> openGroup(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.pumpAndSettle();
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  /// Presses the card's Try again, or Check again on Server and sync while the card has none.
  Future<void> askAgain(WidgetTester t) async {
    final again = find.text('Try again');
    if (again.evaluate().isEmpty) return onServerPage(t, 'Check again');
    await t.tap(again);
    await t.pumpAndSettle();
  }

  Color red(WidgetTester t, String text) =>
      Theme.of(t.element(find.text(text))).colorScheme.error;

  /// The row titled [title] is greyed out, says [words], and pressing it opens nothing.
  Future<void> greyed(WidgetTester t, String title, String words) async {
    final row = find.ancestor(
      of: find.text(title),
      matching: find.byType(ListTile),
    );
    await t.ensureVisible(row);
    await t.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text(words)),
      findsOneWidget,
      reason: title,
    );
    expect(t.widget<ListTile>(row).enabled, isFalse, reason: title);
    final pages = find.byType(Scaffold, skipOffstage: false).evaluate().length;
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(
      find.byType(Scaffold, skipOffstage: false).evaluate().length,
      pages,
      reason: title,
    );
  }

  group('the server card', () {
    testWidgets('a server that lacks what the app offers names the version to '
        'update to, and does not say Connected until it is updated', (t) async {
      await open(t);
      expect(find.text(_outdated), findsOneWidget);
      expect(find.textContaining('Connected'), findsNothing);
      // nothing failed: the warning mark, not the danger red, and Check again rather than Try again
      expect(t.widget<Text>(find.text(_outdated)).style?.color, isNull);
      expect(find.text('Try again'), findsNothing);

      server.upToDate();
      await onServerPage(t, 'Check again');
      expect(find.text('Connected (version 3.22.0)'), findsOneWidget);
      expect(find.textContaining('or newer'), findsNothing);
    });

    testWidgets('a server that no longer serves this version of the app says '
        'the APP needs updating, to which version, in red; a minimum the app '
        'meets, or one that is not a version, changes nothing', (t) async {
      await open(
        t,
        world: (s) => s
          ..upToDate()
          ..minAppVersion = '99.1.0',
      );
      const words =
          'This server needs version 99.1.0 of the app or newer. Update the app.';
      expect(find.text(words), findsOneWidget);
      expect(t.widget<Text>(find.text(words)).style?.color, red(t, words));
      expect(find.textContaining('Connected'), findsNothing);
      expect(find.textContaining('Update your Tippani server'), findsNothing);

      for (final fine in <Object>['0.2.0', 'soon', '1.2.3.4', 42, '', 'v']) {
        server.minAppVersion = fine;
        await askAgain(t);
        expect(
          find.text('Connected (version 3.22.0)'),
          findsOneWidget,
          reason: '$fine',
        );
        expect(find.textContaining('Update the app'), findsNothing);
      }
    });

    testWidgets('an unpaired phone is told the server answers and that it is '
        'not paired, never Connected beside Pair this phone', (t) async {
      await open(t, pair: false, world: (s) => s.upToDate());
      expect(
        find.text(
          'Found Tippani 3.22.0. This phone is not paired with it yet.',
        ),
        findsOneWidget,
      );
      expect(find.text('Pair this phone'), findsOneWidget);
      expect(find.textContaining('Connected'), findsNothing);
    });

    testWidgets('a server that cannot be reached outranks the version it last '
        'gave', (t) async {
      await open(t);
      expect(find.text(_outdated), findsOneWidget);
      server.unreachable = true;
      await onServerPage(t, 'Check again');
      expect(find.text(_outdated), findsNothing);
      expect(find.textContaining('Connected'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('the rows a server lacks', () {
    testWidgets('each is greyed out and says the one sentence with the one '
        'version to update to, the card\'s', (t) async {
      await open(t);
      await openGroup(t, 'Connections');
      await greyed(
        t,
        'Audiobookshelf',
        'Update your Tippani server to 3.19 or newer.',
      );
      await greyed(
        t,
        'Grimmory',
        'Update your Tippani server to 3.19 or newer.',
      );
      await greyed(
        t,
        'E-readers',
        'Update your Tippani server to 3.19 or newer.',
      );
      // the speech models are with the clips they read, under Listening
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await openGroup(t, 'Listening');
      await pressText(t, 'Clips into words');
      await greyed(
        t,
        'Server’s speech models',
        'Update your Tippani server to 3.19 or newer.',
      );

      // the server is updated: every row opens again
      server.upToDate();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await onServerPage(t, 'Check again');
      await openGroup(t, 'Connections');
      expect(find.textContaining('Update your Tippani server'), findsNothing);
      final pages = find
          .byType(Scaffold, skipOffstage: false)
          .evaluate()
          .length;
      await t.tap(find.text('Grimmory'));
      await t.pumpAndSettle();
      expect(
        find.byType(Scaffold, skipOffstage: false).evaluate().length,
        greaterThan(pages),
      );
      expect(find.textContaining('Update your Tippani server'), findsNothing);
    });

    testWidgets('translation, for an admin, says its version too', (t) async {
      await open(t, admin: true, world: (s) => s.revision = 18);
      await openGroup(t, 'Server admin');
      await greyed(
        t,
        'Offer translation',
        'Update your Tippani server to 3.19 or newer.',
      );
    });

    testWidgets('Audiobooks on a server without the gateway says which version '
        'brings it, and offers no form that would only repeat it', (t) async {
      await open(t);
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Listen'),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Update your Tippani server to 3.19 or newer.'),
        findsOneWidget,
      );
      expect(find.text('Audiobookshelf settings'), findsNothing);
    });
  });
}
