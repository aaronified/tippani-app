import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/gateway_abs_client.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/libraries_screen.dart';
import 'package:tippani/screens/listen/work_formats.dart';

import '../support/fake_listen.dart';
import '../support/memory_library.dart';

/// Whether Audiobookshelf is usable is one question (AbsAccount.available), answered by the Tippani server's
/// gateway alone (ADR-0059). Each Listen entry point is checked for connected and not connected, and for changing
/// when the server is connected or disconnected.
void main() {
  late MemoryLibrary library;
  late MemoryEditionStore editions;
  late Work work;
  var serverConnected = true;
  var serverHasFeature = true;
  var opened = 0;

  AbsAccount account() {
    final g = AbsGateway(
      run: <T>(Future<T> Function(ApiClient c) run) => run(
        ApiClient(
          base: Uri.parse('https://tippani.example/api'),
          token: 'device-token',
          client: MockClient((req) async {
            if (req.url.path == '/api/integrations/abs') {
              return http.Response(
                jsonEncode({
                  'connected': serverConnected,
                  'needs_login': false,
                  'offline': false,
                  'address': 'https://abs.example',
                  'username': 'test',
                  'libraries': <String>[],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('{}', 404);
          }),
        ),
      ),
      capabilities: () => Capabilities(
        version: '3.12.0',
        apiRevision: 15,
        minClientRevision: 1,
        features: serverHasFeature ? {'abs-gateway'} : {},
      ),
    );
    return AbsAccount(gateway: g, account: () => 'phone');
  }

  /// A kit whose server is connected to Audiobookshelf or not.
  Future<ListenKit> makeKit({required bool gateway}) async {
    serverConnected = gateway;
    final a = account();
    await a.load();
    await a.gatewayChanged();
    return ListenKit(
      abs: a,
      player: ListenController(FakeListenBackend()),
      prefs: ListenPrefs(),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    library = MemoryLibrary();
    editions = MemoryEditionStore();
    serverConnected = true;
    serverHasFeature = true;
    opened = 0;
    work = await library.addWork(const WorkDraft(title: 'Sapiens'));
    await editions.put(
      Edition(
        workId: work.id,
        type: EditionType.audio,
        sourceId: 'abs',
        remoteId: 'li-1',
      ),
    );
  });

  Future<void> show(WidgetTester t, ListenKit kit, Widget screen) async {
    await t.binding.setSurfaceSize(const Size(800, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: editions,
          openAbsSettings: (_) => opened++,
          child: MaterialApp(home: screen),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Widget tab(ListenKit kit) => Scaffold(body: AbsTab(kit: kit));
  Widget formats() => Scaffold(body: WorkFormats(work: work, quotes: 2));
  Widget play() => Scaffold(
    body: const SizedBox.shrink(),
    floatingActionButton: WorkPlayButton(work: work),
  );

  group('AbsAccount.available', () {
    for (final connected in [true, false]) {
      test('a server connected: $connected is available: $connected', () async {
        final kit = await makeKit(gateway: connected);
        expect(kit.abs.available, connected);
      });
    }

    test('a server with no abs-gateway feature does not count', () async {
      serverHasFeature = false;
      final kit = await makeKit(gateway: true);
      expect(kit.abs.available, isFalse);
    });
  });

  group('the Audiobookshelf tab', () {
    testWidgets('connected through the server, with Browse', (t) async {
      final kit = await makeKit(gateway: true);
      await show(t, kit, tab(kit));
      expect(find.byKey(const ValueKey('abs-via-server')), findsOneWidget);
      expect(
        find.text('Connected through your Tippani server'),
        findsOneWidget,
      );
      expect(find.text('Browse audiobooks'), findsOneWidget);
      expect(find.text('Listening history'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('abs-open-server-settings')));
      expect(opened, 1);
    });

    testWidgets(
      'on a Settings page, Audiobookshelf settings is a row of the card, lined up with the rows under it',
      (t) async {
        final kit = await makeKit(gateway: true);
        await show(
          t,
          kit,
          Scaffold(
            body: AbsEntries(
              kit: kit,
              more: const [ListTile(title: Text('Read aloud'))],
            ),
          ),
        );
        final settings = find.text('Audiobookshelf settings');
        expect(settings, findsOneWidget);
        expect(
          t.getTopLeft(settings).dx,
          t.getTopLeft(find.text('Browse audiobooks')).dx,
        );
        expect(
          t.getTopLeft(settings).dy,
          lessThan(t.getTopLeft(find.text('Browse audiobooks')).dy),
        );
        expect(
          find.textContaining('Connected through your Tippani server'),
          findsOneWidget,
        );
        await t.tap(settings);
        expect(opened, 1);
      },
    );

    testWidgets(
      'not connected: asks to connect, pointing to the server settings',
      (t) async {
        final kit = await makeKit(gateway: false);
        await show(t, kit, tab(kit));
        expect(
          find.byKey(const ValueKey('abs-connect-prompt')),
          findsOneWidget,
        );
        expect(find.text('Browse audiobooks'), findsNothing);
        expect(find.text('Listening history'), findsNothing);
        expect(find.text('Check the server'), findsNothing);
        await t.tap(find.byKey(const ValueKey('abs-open-server-settings')));
        expect(opened, 1);
      },
    );

    testWidgets(
      'connect and disconnect on the server update it with no restart',
      (t) async {
        final kit = await makeKit(gateway: false);
        await show(t, kit, tab(kit));
        expect(find.text('Browse audiobooks'), findsNothing);
        // the settings screen connects the server, then says so
        serverConnected = true;
        await kit.abs.gatewayChanged();
        await t.pumpAndSettle();
        expect(find.text('Browse audiobooks'), findsOneWidget);
        expect(find.byKey(const ValueKey('abs-connect-prompt')), findsNothing);
        serverConnected = false;
        await kit.abs.gatewayChanged();
        await t.pumpAndSettle();
        expect(find.text('Browse audiobooks'), findsNothing);
        expect(
          find.byKey(const ValueKey('abs-connect-prompt')),
          findsOneWidget,
        );
      },
    );
  });

  group('a work with an audiobook', () {
    testWidgets('connected: Listen is offered', (t) async {
      final kit = await makeKit(gateway: true);
      await show(t, kit, play());
      expect(find.byKey(const ValueKey('work-play')), findsOneWidget);
      await show(t, kit, formats());
      expect(find.byTooltip('Audiobook · Stream only'), findsOneWidget);
    });

    testWidgets(
      'not connected: no Listen button, and the tile leads to the server settings',
      (t) async {
        final kit = await makeKit(gateway: false);
        await show(t, kit, play());
        expect(find.byKey(const ValueKey('work-play')), findsNothing);
        await show(t, kit, formats());
        expect(find.byTooltip('Audiobook · Connect to listen'), findsOneWidget);
        await t.tap(find.byTooltip('Audiobook · Connect to listen'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(opened, 1);
      },
    );

    testWidgets(
      'a stale not-connected answer is asked again: the tile does not send a connected reader to settings',
      (t) async {
        final kit = await makeKit(gateway: false);
        await show(t, kit, formats());
        // the server became connected, and nothing told the app
        serverConnected = true;
        await t.tap(find.byTooltip('Audiobook · Connect to listen'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(opened, 0);
        expect(kit.abs.available, isTrue);
      },
    );

    testWidgets('the Listen button follows a connect and a disconnect', (
      t,
    ) async {
      final kit = await makeKit(gateway: false);
      await show(t, kit, play());
      expect(find.byKey(const ValueKey('work-play')), findsNothing);
      serverConnected = true;
      await kit.abs.gatewayChanged();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('work-play')), findsOneWidget);
      serverConnected = false;
      await kit.abs.gatewayChanged();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('work-play')), findsNothing);
    });
  });
}
