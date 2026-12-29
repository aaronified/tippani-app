import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/abs_gateway.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/screens/abs_gateway_screen.dart';

/// THE SERVER'S AUDIOBOOKSHELF SETTINGS SCREEN against a stand-in for the server's routes (Tippani ADR-0937,
/// ADR-0939), answering through a mock HTTP client that records every request.
class _Gateway {
  Map<String, Object?> status = {'connected': false};
  var libraries = <Map<String, Object?>>[
    {'id': 'lib-1', 'name': 'Audiobooks', 'chosen': true},
    {'id': 'lib-2', 'name': 'Podcasts of books', 'chosen': false},
  ];
  final seen = <String>[];

  /// The next request to this route answers with this refusal.
  final refuse = <String, (int, String)>{};

  /// A route that waits for this before it answers: a request that is still running.
  final hold = <String, Completer<void>>{};

  late final client = MockClient((req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api', '')}';
    seen.add(req.body.isEmpty ? key : '$key ${req.body}');
    final wait = hold[key];
    if (wait != null) await wait.future;
    final no = refuse.remove(key);
    if (no != null) return _json({'error': no.$2}, no.$1);
    switch (key) {
      case 'GET /integrations/abs':
        return _json(status);
      case 'PUT /integrations/abs':
        final b = jsonDecode(req.body) as Map;
        status = {
          'connected': true,
          'address': b['address'],
          'username': b['username'],
          'libraries': <String>['lib-1'],
        };
        return _json(status);
      case 'DELETE /integrations/abs':
        status = {'connected': false};
        return http.Response('', 204);
      case 'GET /integrations/abs/libraries':
        return _json({'libraries': libraries});
      case 'PUT /integrations/abs/libraries':
        return _json(status);
      case 'POST /integrations/abs/sync':
        return _json({'job_id': 7});
    }
    return _json({'error': 'no such route'}, 404);
  });

  AbsGatewayCall get call =>
      <T>(Future<T> Function(AbsGatewayApi api) run) => run(
        AbsGatewayApi(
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
  version: '3.12.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: features,
);

void main() {
  late _Gateway server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Gateway();
  });

  Future<void> show(
    WidgetTester t, {
    Set<String> features = const {absGatewayFeature},
    AbsAccount? phone,
    DateTime Function()? now,
  }) async {
    await t.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: AbsGatewayScreen(
            call: server.call,
            capabilities: caps(features),
            phone: phone,
            now: now,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  bool enabled(WidgetTester t, Finder button) =>
      t.widget<ButtonStyleButton>(button).onPressed != null;

  Map<String, Object?> connectedStatus({String lastRunAt = ''}) => {
    'connected': true,
    'address': 'https://abs.example.org',
    'username': 'aro',
    'libraries': ['lib-1'],
    'last_run_at': lastRunAt,
    'last_outcome': 'ok',
    'linked': 12,
    'missing': 3,
  };

  testWidgets('not connected: the words, three fields and Connect', (t) async {
    await show(t);
    expect(find.textContaining('Your server signs in once'), findsOne);
    expect(field('Host'), findsOneWidget);
    expect(field('Port'), findsOneWidget);
    expect(find.text('Use HTTPS'), findsOneWidget);
    // the line that says a whole address can be pasted is in the form itself
    expect(find.textContaining('Paste a whole address'), findsOneWidget);
    expect(field('Username'), findsOneWidget);
    expect(field('Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
  });

  testWidgets('the password can be shown as it is typed', (t) async {
    await show(t);
    await t.enterText(field('Password'), 'hunter2');
    bool hidden() => t
        .widget<EditableText>(
          find.descendant(
            of: field('Password'),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;
    expect(hidden(), isTrue);
    await t.tap(find.byTooltip('Show password'));
    await t.pump();
    expect(hidden(), isFalse);
  });

  testWidgets('Connect sends address, username and password, then forgets '
      'the password and shows the connection', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'https://abs.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'hunter2');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/abs {'),
    );
    expect(jsonDecode(put.substring('PUT /integrations/abs '.length)), {
      'address': 'https://abs.example.org',
      'username': 'aro',
      'password': 'hunter2',
    });
    // the form is gone with the password, and no widget still holds it
    expect(find.text('hunter2'), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('aro on abs.example.org'), findsOneWidget);
    expect(field('Password'), findsNothing);
  });

  testWidgets('host and port typed apart are joined into the same address '
      'the app has always sent', (t) async {
    await show(t);
    await t.enterText(field('Host'), '192.168.0.75');
    await t.enterText(field('Port'), '13378');
    await t.tap(find.byType(SwitchListTile));
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/abs {'),
    );
    expect(
      (jsonDecode(put.substring('PUT /integrations/abs '.length))
          as Map)['address'],
      'http://192.168.0.75:13378',
    );
  });

  testWidgets('HTTPS with the port left empty sends just https://host, as '
      'behind a proxy', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'abs.example.net');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/abs {'),
    );
    expect(
      (jsonDecode(put.substring('PUT /integrations/abs '.length))
          as Map)['address'],
      'https://abs.example.net',
    );
  });

  testWidgets('pasting a whole address fills the port and the switch', (
    t,
  ) async {
    await show(t);
    await t.enterText(field('Host'), 'http://192.168.0.75:3015');
    await t.pump();
    expect(t.widget<TextField>(field('Host')).controller!.text, '192.168.0.75');
    expect(t.widget<TextField>(field('Port')).controller!.text, '3015');
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });

  testWidgets('a port that is not a number is said and nothing is sent', (
    t,
  ) async {
    await show(t);
    await t.enterText(field('Host'), 'abs.example.net');
    await t.enterText(field('Port'), '99999');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    expect(
      server.seen.where((s) => s.startsWith('PUT /integrations/abs')),
      isEmpty,
    );
    expect(find.textContaining('The port is a number'), findsWidgets);
    expect(find.textContaining('That is not a host'), findsNothing);
  });

  testWidgets('a refusal stays under the password in the server\'s words, and '
      'the password is cleared', (t) async {
    await show(t);
    server.refuse['PUT /integrations/abs'] = (
      401,
      'Audiobookshelf did not accept that username or password.',
    );
    await t.enterText(field('Host'), 'https://abs.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'wrong');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    expect(
      find.text('Audiobookshelf did not accept that username or password.'),
      findsOneWidget,
    );
    expect(t.widget<TextField>(field('Password')).controller!.text, isEmpty);
    // nothing times it out
    await t.pump(const Duration(seconds: 30));
    expect(
      find.text('Audiobookshelf did not accept that username or password.'),
      findsOneWidget,
    );
    expect(find.text('Connected'), findsNothing);
  });

  testWidgets('while it connects, the button spins and the screen says so', (
    t,
  ) async {
    await show(t);
    final wait = server.hold['PUT /integrations/abs'] = Completer<void>();
    await t.enterText(field('Host'), 'https://abs.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    expect(find.text('Connecting…'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'Connect'),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    wait.complete();
    await t.pumpAndSettle();
    expect(find.text('Connecting…'), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('Sync now spins until the server has taken the press', (t) async {
    server.status = connectedStatus();
    await show(t);
    final wait = server.hold['POST /integrations/abs/sync'] = Completer<void>();
    await t.ensureVisible(find.widgetWithText(FilledButton, 'Sync now'));
    await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
    await t.pump();
    expect(find.text('Starting sync…'), findsOneWidget);
    wait.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Starting sync…'), findsNothing);
    // the run is followed for a while; let it give up before the test ends
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 10));
  });

  testWidgets('Connect is not greyed out while the request runs', (t) async {
    await show(t);
    final wait = server.hold['PUT /integrations/abs'] = Completer<void>();
    await t.enterText(field('Host'), 'https://abs.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pump();
    expect(enabled(t, find.widgetWithText(FilledButton, 'Connect')), isTrue);
    // a second tap while it runs sends nothing more
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pump();
    expect(
      server.seen.where((s) => s.startsWith('PUT /integrations/abs')),
      hasLength(1),
    );
    wait.complete();
    await t.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('connected: status block, libraries as checkboxes, last sync', (
    t,
  ) async {
    final at = DateTime.utc(2026, 12, 2, 10);
    server.status = connectedStatus(lastRunAt: at.toIso8601String());
    await show(t, now: () => at.add(const Duration(minutes: 5)));
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('aro on abs.example.org'), findsOneWidget);
    expect(
      find.text('Synced 5 min ago · 12 linked, 3 missing'),
      findsOneWidget,
    );
    expect(find.text('Libraries'), findsOneWidget);
    expect(
      t
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Audiobooks'),
          )
          .value,
      isTrue,
    );
    expect(
      t
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Podcasts of books'),
          )
          .value,
      isFalse,
    );
    expect(find.text('Sync now'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(
      find.textContaining('Keeps your books and progress'),
      findsOneWidget,
    );
  });

  testWidgets('choosing a library sends the chosen ids and starts no sync', (
    t,
  ) async {
    server.status = connectedStatus();
    await show(t);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Podcasts of books'));
    await t.pumpAndSettle();
    final puts = server.seen.where(
      (s) => s.startsWith('PUT /integrations/abs/libraries'),
    );
    expect(puts, hasLength(1));
    expect(
      jsonDecode(
        puts.single.substring('PUT /integrations/abs/libraries '.length),
      ),
      {
        'libraries': ['lib-1', 'lib-2'],
      },
    );
    expect(server.seen.where((s) => s.contains('/sync')), isEmpty);
  });

  testWidgets('Sync now calls the route, says so, and nothing is locked', (
    t,
  ) async {
    server.status = connectedStatus();
    await show(t);
    final wait = server.hold['POST /integrations/abs/sync'] = Completer<void>();
    await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
    await t.pump();
    // while the call is out, the buttons and the list still answer
    expect(enabled(t, find.widgetWithText(FilledButton, 'Sync now')), isTrue);
    expect(
      enabled(t, find.widgetWithText(OutlinedButton, 'Disconnect')),
      isTrue,
    );
    await t.tap(find.widgetWithText(CheckboxListTile, 'Podcasts of books'));
    await t.pump();
    expect(
      t
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Podcasts of books'),
          )
          .value,
      isTrue,
    );
    wait.complete();
    await t.pumpAndSettle();
    expect(find.text('Sync started'), findsOneWidget);
    // the sync was asked for before the library change, in the order tapped
    final order = server.seen
        .where(
          (s) =>
              s.contains('/sync') ||
              s.startsWith('PUT /integrations/abs/libraries'),
        )
        .toList();
    expect(order.first, startsWith('POST /integrations/abs/sync'));
    expect(order.last, startsWith('PUT /integrations/abs/libraries'));
    // the message stays
    await t.pump(const Duration(seconds: 30));
    expect(find.text('Sync started'), findsOneWidget);
  });

  testWidgets('Sync now says Synced, or why not, once the server has run it', (
    t,
  ) async {
    for (final (ran, outcome, why, said) in [
      ('2030-01-01T00:00:00Z', 'ok', '', 'Synced'),
      (
        '2030-01-02T00:00:00Z',
        'failed',
        'The disk is full.',
        "Couldn't sync: The disk is full",
      ),
    ]) {
      server.status = connectedStatus();
      await show(t);
      await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
      // the server is running it
      server.status = {...connectedStatus(), 'syncing': true};
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Sync started'), findsOneWidget);
      server.status = {
        ...connectedStatus(),
        'last_run_at': ran,
        'last_outcome': outcome,
        'last_message': why,
      };
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.text(said), findsOneWidget);
      expect(find.text('Sync started'), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a refused Sync now says why and stays on screen', (t) async {
    server.status = connectedStatus();
    await show(t);
    server.refuse['POST /integrations/abs/sync'] = (
      502,
      'Audiobookshelf could not be reached.',
    );
    await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
    await t.pumpAndSettle();
    expect(
      find.text("Couldn't sync: Audiobookshelf could not be reached"),
      findsOneWidget,
    );
    expect(find.text('Sync started'), findsNothing);
  });

  testWidgets('Disconnect sends DELETE and returns to the form, keeping '
      'the address and username', (t) async {
    server.status = connectedStatus();
    await show(t);
    await t.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await t.pumpAndSettle();
    expect(server.seen, contains('DELETE /integrations/abs'));
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    expect(t.widget<TextField>(field('Username')).controller!.text, 'aro');
  });

  testWidgets('needs signing in again: the warning, prefilled, empty password, '
      'Sign in', (t) async {
    server.status = {...connectedStatus(), 'needs_login': true};
    await show(t);
    expect(find.textContaining('needs your password again'), findsOneWidget);
    // the saved address is shown split: the host, no port, HTTPS on
    expect(
      t.widget<TextField>(field('Host')).controller!.text,
      'abs.example.org',
    );
    expect(t.widget<TextField>(field('Port')).controller!.text, '');
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    expect(t.widget<TextField>(field('Username')).controller!.text, 'aro');
    expect(t.widget<TextField>(field('Password')).controller!.text, isEmpty);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Connect'), findsNothing);
  });

  testWidgets('a server too old shows the message and no form, and asks '
      'nothing', (t) async {
    await show(t, features: const {});
    expect(
      find.text('Update your Tippani server to 3.19 or newer.'),
      findsOneWidget,
    );
    // the phone has had no sign-in of its own since ADR-0059, so the screen no longer promises one
    expect(find.textContaining('the phone signs in directly'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(server.seen, isEmpty);
  });

  testWidgets('a server that cannot read the connection says so in a plain '
      'sentence, keeps its own words behind Details, and can try again', (
    t,
  ) async {
    server.refuse['GET /integrations/abs'] = (
      502,
      'no such route: GET /integrations/abs',
    );
    await show(t);
    expect(find.text('Could not read the connection.'), findsOneWidget);
    expect(find.textContaining('no such route'), findsNothing);
    await t.tap(find.text('Details'));
    await t.pumpAndSettle();
    expect(find.text('no such route: GET /integrations/abs'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
  });

  testWidgets('the server in offline mode says so', (t) async {
    server.status = {
      'connected': true,
      'offline': true,
      'address': 'https://abs.example.org',
      'username': 'aro',
    };
    await show(t);
    expect(
      find.text('Offline mode: Audiobookshelf is not contacted.'),
      findsOneWidget,
    );
    expect(server.seen.where((s) => s.contains('libraries')), isEmpty);
  });
}
