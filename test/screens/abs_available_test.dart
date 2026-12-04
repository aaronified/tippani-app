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
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/abs/gateway_abs_client.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/libraries_screen.dart';
import 'package:tippani/screens/listen/work_formats.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

/// Whether Audiobookshelf is usable is one question (AbsAccount.available) with two routes: the phone's own sign-in
/// and the Tippani server's gateway (ADR-0058). Each Listen entry point is checked for direct only, gateway only,
/// both and neither, and for changing when the server is connected or disconnected.
void main() {
  late FakeAbs abs;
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
    return AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: abs.client,
      gateway: g,
    );
  }

  /// A kit whose phone is signed in directly or not, and whose server is connected to Audiobookshelf or not.
  Future<ListenKit> makeKit({
    required bool direct,
    required bool gateway,
  }) async {
    serverConnected = gateway;
    final a = account();
    if (direct) {
      await a.signInWithPassword('https://abs.example', 'test', '1234');
    }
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
    abs = FakeAbs();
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
    for (final c in [
      (direct: true, gateway: false, want: true),
      (direct: false, gateway: true, want: true),
      (direct: true, gateway: true, want: true),
      (direct: false, gateway: false, want: false),
    ]) {
      test('direct ${c.direct}, gateway ${c.gateway} is ${c.want}', () async {
        final kit = await makeKit(direct: c.direct, gateway: c.gateway);
        expect(kit.abs.available, c.want);
        expect(kit.abs.signedIn, c.direct);
        expect(kit.abs.viaGateway, c.gateway);
      });
    }

    test('a server with no abs-gateway feature does not count', () async {
      serverHasFeature = false;
      final kit = await makeKit(direct: false, gateway: true);
      expect(kit.abs.available, isFalse);
    });
  });

  group('the Audiobookshelf tab', () {
    testWidgets('direct only: signed in, with Browse', (t) async {
      final kit = await makeKit(direct: true, gateway: false);
      await show(t, kit, tab(kit));
      expect(find.text('Signed in as test'), findsOneWidget);
      expect(find.text('Open your library'), findsOneWidget);
      expect(find.byKey(const ValueKey('abs-via-server')), findsNothing);
      expect(find.byKey(const ValueKey('abs-connect-prompt')), findsNothing);
    });

    testWidgets('gateway only: connected through the server, with Browse', (
      t,
    ) async {
      final kit = await makeKit(direct: false, gateway: true);
      await show(t, kit, tab(kit));
      expect(find.byKey(const ValueKey('abs-via-server')), findsOneWidget);
      expect(
        find.text('Connected through your Tippani server'),
        findsOneWidget,
      );
      expect(find.text('Open your library'), findsOneWidget);
      expect(find.text('Listening history'), findsOneWidget);
      // the direct sign-in is still offered
      expect(find.text('Check the server'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('abs-open-server-settings')));
      expect(opened, 1);
    });

    testWidgets('both: the direct sign-in view, with Browse', (t) async {
      final kit = await makeKit(direct: true, gateway: true);
      await show(t, kit, tab(kit));
      expect(find.text('Signed in as test'), findsOneWidget);
      expect(find.text('Open your library'), findsOneWidget);
    });

    testWidgets(
      'neither: asks to connect, pointing to the server settings first',
      (t) async {
        final kit = await makeKit(direct: false, gateway: false);
        await show(t, kit, tab(kit));
        expect(
          find.byKey(const ValueKey('abs-connect-prompt')),
          findsOneWidget,
        );
        expect(find.text('Open your library'), findsNothing);
        expect(find.text('Listening history'), findsNothing);
        // the direct sign-in is still there, under the prompt
        expect(find.text('Check the server'), findsOneWidget);
        final prompt = t.getTopLeft(
          find.byKey(const ValueKey('abs-connect-prompt')),
        );
        final form = t.getTopLeft(find.text('Check the server'));
        expect(prompt.dy, lessThan(form.dy));
        await t.tap(find.byKey(const ValueKey('abs-open-server-settings')));
        expect(opened, 1);
      },
    );

    testWidgets(
      'connect and disconnect on the server update it with no restart',
      (t) async {
        final kit = await makeKit(direct: false, gateway: false);
        await show(t, kit, tab(kit));
        expect(find.text('Open your library'), findsNothing);
        // the settings screen connects the server, then says so
        serverConnected = true;
        await kit.abs.gatewayChanged();
        await t.pumpAndSettle();
        expect(find.text('Open your library'), findsOneWidget);
        expect(find.byKey(const ValueKey('abs-connect-prompt')), findsNothing);
        serverConnected = false;
        await kit.abs.gatewayChanged();
        await t.pumpAndSettle();
        expect(find.text('Open your library'), findsNothing);
        expect(
          find.byKey(const ValueKey('abs-connect-prompt')),
          findsOneWidget,
        );
      },
    );
  });

  group('a work with an audiobook', () {
    testWidgets('direct only, gateway only and both: Listen is offered', (
      t,
    ) async {
      for (final c in [(true, false), (false, true), (true, true)]) {
        final kit = await makeKit(direct: c.$1, gateway: c.$2);
        await show(t, kit, play());
        expect(
          find.byKey(const ValueKey('work-play')),
          findsOneWidget,
          reason: 'direct ${c.$1} gateway ${c.$2}',
        );
        await show(t, kit, formats());
        expect(find.byTooltip('Audiobook · Stream only'), findsOneWidget);
      }
    });

    testWidgets(
      'neither: no Listen button, and the tile leads to the server settings',
      (t) async {
        final kit = await makeKit(direct: false, gateway: false);
        await show(t, kit, play());
        expect(find.byKey(const ValueKey('work-play')), findsNothing);
        await show(t, kit, formats());
        expect(find.byTooltip('Audiobook · Connect to listen'), findsOneWidget);
        await t.tap(find.byTooltip('Audiobook · Connect to listen'));
        expect(opened, 1);
      },
    );

    testWidgets('the Listen button follows a connect and a disconnect', (
      t,
    ) async {
      final kit = await makeKit(direct: false, gateway: false);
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
