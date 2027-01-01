import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/speech_models_admin_screen.dart';

/// THE SERVER'S SPEECH MODELS SCREEN (Settings > Server > Speech models, ADR-0054) against a stand-in for the server's
/// routes (Tippani ADR-0941), answering through a mock HTTP client that records every request.
class _Server {
  final models = <String, Map<String, Object?>>{
    whisperTinyId: _model(whisperTinyId, 'absent', 104),
    whisperBaseId: _model(whisperBaseId, 'absent', 161),
  };
  final seen = <String>[];

  /// The next request to this route answers with this refusal.
  final refuse = <String, (int, String)>{};

  /// A route that waits for this before it answers: a request that is still running.
  final hold = <String, Completer<void>>{};

  static Map<String, Object?> _model(String id, String state, int mb) => {
    'id': id,
    'language': 'en',
    'size_bytes': mb * 1048576,
    'state': state,
    'message': '',
    'files': <Object?>[],
    'licence': 'MIT',
    'source': 'huggingface',
  };

  int get lists => seen.where((s) => s == 'GET /models/speech').length;

  int get posts => seen.where((s) => s.startsWith('POST')).length;

  late final client = MockClient((req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api', '')}';
    seen.add(key);
    final wait = hold[key];
    if (wait != null) await wait.future;
    final no = refuse.remove(key);
    if (no != null) return _json({'error': no.$2}, no.$1);
    if (key == 'GET /models/speech') {
      return _json({'models': models.values.toList()});
    }
    final fetch = RegExp(r'^POST /admin/models/speech/([^/]+)/fetch$');
    final f = fetch.firstMatch(key);
    if (f != null) {
      models[f.group(1)!]!['state'] = 'fetching';
      return _json({'job_id': 3, 'running': false, 'state': 'fetching'}, 202);
    }
    final del = RegExp(r'^DELETE /admin/models/speech/([^/]+)$')
        .firstMatch(key);
    if (del != null) {
      models[del.group(1)!]!['state'] = 'absent';
      return _json(models[del.group(1)!]!);
    }
    return _json({'error': 'no such route'}, 404);
  });

  SpeechModelsCall get call =>
      <T>(Future<T> Function(SpeechModelsApi api) run) => run(
        SpeechModelsApi(
          ApiClient(
            base: Uri.parse('https://tippani.example/api'),
            token: 'device-token',
            client: client,
          ),
        ),
      );

  static http.Response _json(Object body, [int code = 200]) => http.Response(
    jsonEncode(body),
    code,
    headers: {'content-type': 'application/json'},
  );
}

Capabilities caps(Set<String> features) => Capabilities(
  version: '3.13.0',
  apiRevision: 16,
  minClientRevision: 1,
  features: features,
);

// the progress bar of a fetching card never stops moving, so pumpAndSettle would never return
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late _Server server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
  });

  Future<void> show(
    WidgetTester t, {
    bool admin = true,
    Set<String> features = const {speechModelsFeature},
    Duration pollEvery = const Duration(seconds: 4),
  }) async {
    await t.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: SpeechModelsAdminScreen(
            call: server.call,
            capabilities: caps(features),
            admin: admin,
            pollEvery: pollEvery,
          ),
        ),
      ),
    );
    await settle(t);
  }

  // a screen that is still polling would leave a timer behind: take it down
  Future<void> leave(WidgetTester t) => t.pumpWidget(const SizedBox());

  final fetchButton = find.text('Fetch to server');
  final removeButton = find.text('Remove from server');
  String tinyFetch() => 'POST /admin/models/speech/$whisperTinyId/fetch';

  testWidgets('a model not on the server says so, with its size', (t) async {
    await show(t);
    expect(find.text('English, small (tiny.en)'), findsOneWidget);
    expect(find.text('English, larger (base.en)'), findsOneWidget);
    expect(find.text('Not on the server'), findsNWidgets(2));
    expect(find.textContaining('About 104 MB'), findsOneWidget);
    expect(find.textContaining('About 161 MB'), findsOneWidget);
    expect(find.textContaining('About 265 MB'), findsOneWidget);
  });

  testWidgets('fetching and ready each show their words', (t) async {
    server.models[whisperTinyId]!['state'] = 'fetching';
    server.models[whisperBaseId]!['state'] = 'ready';
    await show(t);
    expect(find.text('Fetching'), findsOneWidget);
    expect(find.textContaining('Fetching. You can leave'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.textContaining('161 MB on the server'), findsOneWidget);
    expect(removeButton, findsOneWidget);
    // a model being fetched has no button to press
    expect(fetchButton, findsNothing);
    await leave(t);
  });

  testWidgets("a failed model keeps the server's words on the screen", (
    t,
  ) async {
    server.models[whisperTinyId]!['state'] = 'failed';
    server.models[whisperTinyId]!['message'] = 'The file from Hugging Face did not match its checksum, so nothing was kept.';
    await show(t);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.textContaining('did not match its checksum'), findsOneWidget);
    expect(fetchButton, findsNWidgets(2));
  });

  testWidgets('an admin has the buttons; a reader has the words only', (
    t,
  ) async {
    server.models[whisperBaseId]!['state'] = 'ready';
    await show(t);
    expect(fetchButton, findsOneWidget);
    expect(removeButton, findsOneWidget);
    expect(find.textContaining('already have a model keep it'), findsOneWidget);
    await show(t, admin: false);
    expect(fetchButton, findsNothing);
    expect(removeButton, findsNothing);
    expect(find.textContaining('An admin must fetch it'), findsOneWidget);
    expect(find.textContaining('already have a model keep it'), findsNothing);
  });

  testWidgets("Fetch posts to the model's route and the list is read again", (
    t,
  ) async {
    await show(t, pollEvery: const Duration(hours: 1));
    final before = server.lists;
    await t.tap(fetchButton.first);
    await settle(t);
    expect(server.seen, contains(tinyFetch()));
    expect(server.posts, 1);
    expect(server.lists, before + 1);
    expect(find.text('Fetching'), findsOneWidget);
    await leave(t);
  });

  testWidgets(
    'the card changes at once and the screen stays usable while a fetch runs',
    (t) async {
      await show(t, pollEvery: const Duration(hours: 1));
      final gate = server.hold[tinyFetch()] = Completer<void>();
      await t.tap(fetchButton.first);
      await t.pump();
      // the card changed at once and the screen is not locked: the other model has its button
      expect(find.text('Fetching'), findsOneWidget);
      expect(fetchButton, findsOneWidget);
      gate.complete();
      await settle(t);
      expect(server.posts, 1);
      await leave(t);
    },
  );

  testWidgets('Remove sends DELETE, with no question first', (t) async {
    server.models[whisperBaseId]!['state'] = 'ready';
    await show(t);
    await t.tap(removeButton);
    await settle(t);
    expect(find.byType(AlertDialog), findsNothing);
    expect(server.seen, contains('DELETE /admin/models/speech/$whisperBaseId'));
    expect(find.text('Not on the server'), findsNWidgets(2));
    expect(removeButton, findsNothing);
  });

  testWidgets("offline mode (503) keeps the server's words on the screen", (
    t,
  ) async {
    await show(t);
    const words = 'Offline mode: nothing is fetched.';
    server.refuse[tinyFetch()] = (503, words);
    await t.tap(fetchButton.first);
    await settle(t);
    expect(
      find.text("Couldn't fetch: Offline mode: nothing is fetched"),
      findsOneWidget,
    );
    // the card is back to what the server says
    expect(find.text('Not on the server'), findsNWidgets(2));
    await t.pump(const Duration(seconds: 30));
    expect(
      find.text("Couldn't fetch: Offline mode: nothing is fetched"),
      findsOneWidget,
    );
  });

  testWidgets('a 503 with no words still says offline mode', (t) async {
    await show(t);
    server.refuse[tinyFetch()] = (503, '');
    await t.tap(fetchButton.first);
    await settle(t);
    expect(find.textContaining('Offline mode'), findsOneWidget);
  });

  testWidgets('a 403 says only an admin can do this and stays', (t) async {
    await show(t);
    server.refuse[tinyFetch()] = (403, '');
    await t.tap(fetchButton.first);
    await settle(t);
    expect(find.text("Couldn't fetch: Admins only"), findsOneWidget);
    await t.pump(const Duration(seconds: 30));
    expect(find.text("Couldn't fetch: Admins only"), findsOneWidget);
  });

  testWidgets("a refused remove (409) shows the server's words", (t) async {
    server.models[whisperBaseId]!['state'] = 'ready';
    await show(t);
    server.refuse['DELETE /admin/models/speech/$whisperBaseId'] = (
      409,
      'That model is being fetched.',
    );
    await t.tap(removeButton);
    await settle(t);
    expect(find.text('That model is being fetched.'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets(
    'the list is read again while a model is fetching, and stops after',
    (t) async {
      server.models[whisperTinyId]!['state'] = 'fetching';
      await show(t);
      expect(server.lists, 1);
      await t.pump(const Duration(seconds: 4));
      await t.pump();
      expect(server.lists, 2);
      await t.pump(const Duration(seconds: 4));
      await t.pump();
      expect(server.lists, 3);
      // the server finishes: the next read shows Ready and nothing is read after it
      server.models[whisperTinyId]!['state'] = 'ready';
      await t.pump(const Duration(seconds: 4));
      await t.pump();
      expect(server.lists, 4);
      expect(find.text('Ready'), findsOneWidget);
      await t.pump(const Duration(seconds: 60));
      expect(server.lists, 4);
    },
  );

  testWidgets('nothing is read again when no model is fetching', (t) async {
    await show(t);
    expect(server.lists, 1);
    await t.pump(const Duration(seconds: 60));
    expect(server.lists, 1);
  });

  testWidgets('a failed quiet read keeps what is shown', (t) async {
    server.models[whisperTinyId]!['state'] = 'fetching';
    await show(t);
    server.refuse['GET /models/speech'] = (500, 'boom');
    await t.pump(const Duration(seconds: 4));
    await t.pump();
    expect(find.text('Fetching'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
    await leave(t);
  });

  testWidgets('an unreadable list says so in a plain sentence, keeps the '
      'server\'s words behind Details, and can be tried again', (t) async {
    server.refuse['GET /models/speech'] = (500, 'The server is busy.');
    await show(t);
    expect(find.text('Could not read the speech models.'), findsOneWidget);
    expect(find.text('The server is busy.'), findsNothing);
    await t.tap(find.text('Details'));
    await t.pumpAndSettle();
    expect(find.text('The server is busy.'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await settle(t);
    expect(find.text('English, small (tiny.en)'), findsOneWidget);
  });

  testWidgets('an old server gets the plain message and no call', (t) async {
    await show(t, features: const {});
    expect(find.textContaining('Update your Tippani server'), findsOneWidget);
    expect(server.seen, isEmpty);
    expect(fetchButton, findsNothing);
  });
}
