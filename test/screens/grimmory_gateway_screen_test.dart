import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';

/// THE SERVER'S GRIMMORY SETTINGS SCREEN against a stand-in for the server's routes (Tippani ADR-0954 to ADR-0958),
/// answering through a mock HTTP client that records every request. The stand-in says the same words the server does.
class _Server {
  Map<String, Object?> status = {'connected': false};
  var libraries = <Map<String, Object?>>[
    {'id': '1', 'name': 'Books', 'chosen': true},
    {'id': '2', 'name': 'Comics', 'chosen': false},
  ];
  final seen = <String>[];

  /// While set, a database setup is refused in these words, and the status says `failed` in them (as the server does).
  String? dbFails;

  static const dbReadyWords =
      "Grimmory's database at db.example.org:3306 is read as the read-only user tippani_ro. Anything sent back to Grimmory still goes through its API.";
  static const dbLeftWords =
      "Tippani no longer uses a database login. The read-only user tippani_ro@172.18.0.% is still in your database; remove it with DROP USER 'tippani_ro'@'172.18.0.%';";
  static const dbRemovedWords =
      'The read-only user tippani_ro@172.18.0.% was removed from your database.';

  /// The next request to this route answers with this refusal.
  final refuse = <String, (int, String)>{};

  /// A route that waits for this before it answers: a request that is still running.
  final hold = <String, Completer<void>>{};

  static String ratingWords(int scale) => scale == 5 || scale == 10
      ? 'Your own Grimmory rating is read as out of $scale.'
      : "Grimmory's public rating is shown until you say how many stars your own Grimmory rating counts to.";

  static String pushWords(bool push, int scale) {
    if (!push) {
      return 'Nothing is sent to Grimmory. Turn this on to send your reading state and ratings at each sync.';
    }
    if (scale == 0) {
      return 'Your reading state is sent to Grimmory at each sync. Your ratings are not, until you say how many stars Grimmory counts to.';
    }
    return 'Your reading state and your book ratings are sent to Grimmory at each sync.';
  }

  late final client = MockClient((req) async {
    final key = '${req.method} ${req.url.path.replaceFirst('/api', '')}';
    seen.add(req.body.isEmpty ? key : '$key ${req.body}');
    final wait = hold[key];
    if (wait != null) await wait.future;
    final no = refuse.remove(key);
    if (no != null) return _json({'error': no.$2}, no.$1);
    switch (key) {
      case 'GET /integrations/grimmory':
        return _json(status);
      case 'PUT /integrations/grimmory':
        final b = jsonDecode(req.body) as Map;
        status = {
          'connected': true,
          'address': b['address'],
          'username': b['username'],
          'libraries': <String>['1'],
          'rating_scale': 0,
          'rating_words': ratingWords(0),
          'push': false,
          'push_words': pushWords(false, 0),
        };
        return _json(status);
      case 'DELETE /integrations/grimmory':
        final left = status['db_state'] == 'ready';
        status = {'connected': false};
        return left
            ? _json({...status, 'db_words': dbLeftWords})
            : http.Response('', 204);
      case 'PUT /integrations/grimmory/database':
        final b = jsonDecode(req.body) as Map;
        final fail = dbFails;
        if (fail != null) {
          status = {...status, 'db_state': 'failed', 'db_words': fail};
          return _json({'error': fail}, 502);
        }
        status = {
          ...status,
          'db_state': 'ready',
          'db_words': dbReadyWords,
          'db_host': b['host'],
          'db_port': b['port'],
          'db_name': b['name'],
          'db_user': 'tippani_ro',
        };
        return _json(status);
      case 'DELETE /integrations/grimmory/database':
        final removed = req.body.isNotEmpty;
        final wasReady = status['db_state'] == 'ready';
        status = {
          for (final e in status.entries)
            if (!e.key.startsWith('db_')) e.key: e.value,
          'db_state': 'not_set_up',
        };
        return _json({
          ...status,
          if (wasReady) 'words': removed ? dbRemovedWords : dbLeftWords,
        });
      case 'GET /integrations/grimmory/libraries':
        return _json({'libraries': libraries});
      case 'PUT /integrations/grimmory/libraries':
        return _json(status);
      case 'POST /integrations/grimmory/sync':
        return _json({'job_id': 7});
      case 'PATCH /integrations/grimmory':
        final b = jsonDecode(req.body) as Map;
        final scale = b['rating_scale'] is int
            ? b['rating_scale'] as int
            : status['rating_scale'] as int? ?? 0;
        final push = b['push'] is bool
            ? b['push'] as bool
            : status['push'] == true;
        status = {
          ...status,
          'rating_scale': scale,
          'rating_words': ratingWords(scale),
          'push': push,
          'push_words': pushWords(push, scale),
        };
        return _json(status);
    }
    return _json({'error': 'no such route'}, 404);
  });

  GrimmoryGatewayCall get call =>
      <T>(Future<T> Function(GrimmoryGatewayApi api) run) => run(
        GrimmoryGatewayApi(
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
  version: '3.16.0',
  apiRevision: 22,
  minClientRevision: 1,
  features: features,
);

void main() {
  late _Server server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
  });

  Future<void> show(
    WidgetTester t, {
    Set<String> features = const {grimmoryFeature, grimmoryDatabaseFeature},
    DateTime Function()? now,
  }) async {
    await t.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: GrimmoryGatewayScreen(
            call: server.call,
            capabilities: caps(features),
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

  Map<String, Object?> connectedStatus({
    String lastRunAt = '',
    int scale = 0,
    bool push = false,
  }) => {
    'connected': true,
    'address': 'https://grimmory.example.org',
    'username': 'aro',
    'libraries': ['1'],
    'last_run_at': lastRunAt,
    'last_outcome': 'ok',
    'linked': 412,
    'missing': 3,
    'rating_scale': scale,
    'rating_words': _Server.ratingWords(scale),
    'push': push,
    'push_words': _Server.pushWords(push, scale),
  };

  Map<String, Object?> dbReadyStatus() => {
    ...connectedStatus(),
    'db_state': 'ready',
    'db_words': _Server.dbReadyWords,
    'db_host': 'db.example.org',
    'db_port': 3306,
    'db_name': 'grimmory',
    'db_user': 'tippani_ro',
  };

  Map<String, Object?> dbNotSetUp() => {
    ...connectedStatus(),
    'db_state': 'not_set_up',
  };

  Map<String, Object?> sentBody(String route) => jsonDecode(
    server.seen
        .lastWhere((s) => s.startsWith('$route {'))
        .substring('$route '.length),
  );

  bool pushOn(WidgetTester t) =>
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('not connected: the words, three fields and Connect, and no '
      'ratings section', (t) async {
    await show(t);
    expect(find.textContaining('Your server signs in once'), findsOneWidget);
    expect(field('Host'), findsOneWidget);
    expect(field('Port'), findsOneWidget);
    expect(find.text('Use HTTPS'), findsOneWidget);
    // the line that says a whole address can be pasted is in the form itself
    expect(find.textContaining('Paste a whole address'), findsOneWidget);
    expect(field('Username'), findsOneWidget);
    expect(field('Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
    expect(find.byType(SegmentedButton<int>), findsNothing);
    // the HTTPS switch of the address form is there; the ratings switch is not
    expect(
      find.widgetWithText(SwitchListTile, 'Send ratings and reading state'),
      findsNothing,
    );
  });

  testWidgets('Connect sends address, username and password, then forgets '
      'the password and shows the connection', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'https://grimmory.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'hunter2');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/grimmory {'),
    );
    expect(jsonDecode(put.substring('PUT /integrations/grimmory '.length)), {
      'address': 'https://grimmory.example.org',
      'username': 'aro',
      'password': 'hunter2',
    });
    expect(find.text('hunter2'), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('aro on grimmory.example.org'), findsOneWidget);
    expect(field('Password'), findsNothing);
  });

  testWidgets('a refusal stays under the password in the server\'s words, and '
      'the password is cleared', (t) async {
    await show(t);
    server.refuse['PUT /integrations/grimmory'] = (
      400,
      'Grimmory did not accept that username or password.',
    );
    await t.enterText(field('Host'), 'https://grimmory.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'wrong');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    expect(
      find.text('Grimmory did not accept that username or password.'),
      findsOneWidget,
    );
    expect(t.widget<TextField>(field('Password')).controller!.text, isEmpty);
    await t.pump(const Duration(seconds: 30));
    expect(
      find.text('Grimmory did not accept that username or password.'),
      findsOneWidget,
    );
    expect(find.text('Connected'), findsNothing);
  });

  testWidgets('while it connects, the button spins and the screen says so', (
    t,
  ) async {
    await show(t);
    final wait = server.hold['PUT /integrations/grimmory'] = Completer<void>();
    await t.enterText(field('Host'), 'https://grimmory.example.org');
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
    final wait = server.hold['POST /integrations/grimmory/sync'] =
        Completer<void>();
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
    final wait = server.hold['PUT /integrations/grimmory'] = Completer<void>();
    await t.enterText(field('Host'), 'https://grimmory.example.org');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pump();
    expect(enabled(t, find.widgetWithText(FilledButton, 'Connect')), isTrue);
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pump();
    expect(
      server.seen.where((s) => s.startsWith('PUT /integrations/grimmory')),
      hasLength(1),
    );
    wait.complete();
    await t.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('connected: the status, libraries as checkboxes and the last '
      'sync', (t) async {
    final at = DateTime.utc(2026, 12, 9, 10);
    server.status = connectedStatus(lastRunAt: at.toIso8601String());
    await show(t, now: () => at.add(const Duration(minutes: 5)));
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('aro on grimmory.example.org'), findsOneWidget);
    expect(
      find.text('Synced 5 min ago · 412 linked, 3 missing'),
      findsOneWidget,
    );
    expect(find.text('Libraries'), findsOneWidget);
    expect(
      t
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Books'),
          )
          .value,
      isTrue,
    );
    expect(
      t
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Comics'),
          )
          .value,
      isFalse,
    );
    expect(find.text('Sync now'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(find.textContaining('Keeps every book, quote and rating'), findsOne);
  });

  testWidgets('ratings: only the sending switch, off to start, and no scale to '
      'choose', (t) async {
    server.status = connectedStatus();
    await show(t);
    // Grimmory counts out of 10, so there is no chooser, no heading and no explanation of one
    expect(find.byType(SegmentedButton<int>), findsNothing);
    expect(find.text('Ratings'), findsNothing);
    expect(find.textContaining('map one to one'), findsNothing);
    expect(pushOn(t), isFalse);
    expect(find.textContaining('Audiobook ratings stay in Tippani'), findsOne);
  });

  testWidgets('a status that still carries a scale is read and ignored: no '
      'chooser, and the switch shows what the server holds', (t) async {
    server.status = connectedStatus(scale: 10, push: true);
    await show(t);
    expect(find.byType(SegmentedButton<int>), findsNothing);
    expect(pushOn(t), isTrue);
  });

  testWidgets('the sending switch changes at once, sends only push, and '
      'nothing is locked while it runs', (t) async {
    server.status = connectedStatus(scale: 10);
    await show(t);
    final wait = server.hold['PATCH /integrations/grimmory'] =
        Completer<void>();
    await t.tap(find.byType(SwitchListTile));
    await t.pump();
    expect(pushOn(t), isTrue);
    // the buttons and the chooser still answer
    expect(enabled(t, find.widgetWithText(FilledButton, 'Sync now')), isTrue);
    expect(
      enabled(t, find.widgetWithText(OutlinedButton, 'Disconnect')),
      isTrue,
    );
    wait.complete();
    await t.pumpAndSettle();
    final patch = server.seen.firstWhere(
      (s) => s.startsWith('PATCH /integrations/grimmory '),
    );
    expect(
      jsonDecode(patch.substring('PATCH /integrations/grimmory '.length)),
      {'push': true},
    );
    expect(pushOn(t), isTrue);
  });

  testWidgets(
    'a refused setting stays on screen in the server\'s words and the '
    'screen goes back to what the server holds',
    (t) async {
      server.status = connectedStatus(scale: 10);
      await show(t);
      server.refuse['PATCH /integrations/grimmory'] = (
        400,
        'Grimmory counts stars out of 5 or out of 10. Send 5, 10, or 0 for not said.',
      );
      await t.tap(find.byType(SwitchListTile));
      await t.pumpAndSettle();
      expect(
        find.text(
          'Grimmory counts stars out of 5 or out of 10. Send 5, 10, or 0 for not said.',
        ),
        findsOneWidget,
      );
      // the switch is back where the server has it
      expect(pushOn(t), isFalse);
      await t.pump(const Duration(seconds: 30));
      expect(
        find.text(
          'Grimmory counts stars out of 5 or out of 10. Send 5, 10, or 0 for not said.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the last sync\'s words stay on the card, including why sending '
      'was switched off', (t) async {
    const why =
        'Grimmory did not take a rating (rating must be between 1 and 10), so nothing more is sent. Sending is switched off; turn it on again once that is sorted out.';
    server.status = {...connectedStatus(), 'last_message': why};
    await show(t);
    expect(find.textContaining('Sending is switched off'), findsOneWidget);
    expect(find.textContaining('The last sync did not finish'), findsNothing);
  });

  testWidgets('a failed sync says it did not finish, with the server\'s '
      'words', (t) async {
    server.status = {
      ...connectedStatus(),
      'last_outcome': 'failed',
      'last_message': 'Grimmory could not be reached.',
    };
    await show(t);
    expect(
      find.text('Last sync failed: Grimmory could not be reached.'),
      findsOneWidget,
    );
  });

  testWidgets('choosing a library sends the chosen ids and starts no sync', (
    t,
  ) async {
    server.status = connectedStatus();
    await show(t);
    await t.tap(find.widgetWithText(CheckboxListTile, 'Comics'));
    await t.pumpAndSettle();
    final puts = server.seen.where(
      (s) => s.startsWith('PUT /integrations/grimmory/libraries'),
    );
    expect(puts, hasLength(1));
    expect(
      jsonDecode(
        puts.single.substring('PUT /integrations/grimmory/libraries '.length),
      ),
      {
        'libraries': ['1', '2'],
      },
    );
    expect(server.seen.where((s) => s.contains('/sync')), isEmpty);
  });

  testWidgets('Sync now calls the route, says so, and the message stays', (
    t,
  ) async {
    server.status = connectedStatus();
    await show(t);
    await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
    await t.pumpAndSettle();
    expect(server.seen, contains('POST /integrations/grimmory/sync {}'));
    expect(find.text('Sync started'), findsOneWidget);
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
    server.refuse['POST /integrations/grimmory/sync'] = (
      409,
      'Choose at least one Grimmory library first.',
    );
    await t.tap(find.widgetWithText(FilledButton, 'Sync now'));
    await t.pumpAndSettle();
    expect(
      find.text("Couldn't sync: Choose at least one Grimmory library first"),
      findsOneWidget,
    );
    expect(find.text('Sync started'), findsNothing);
  });

  testWidgets('Disconnect sends DELETE and returns to the form, keeping the '
      'address and username', (t) async {
    server.status = connectedStatus();
    await show(t);
    await t.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
    await t.pumpAndSettle();
    expect(server.seen, contains('DELETE /integrations/grimmory'));
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    expect(t.widget<TextField>(field('Username')).controller!.text, 'aro');
    expect(find.byType(SegmentedButton<int>), findsNothing);
  });

  testWidgets('Grimmory on a port over plain HTTP is joined into the address '
      'the app has always sent', (t) async {
    await show(t);
    await t.enterText(field('Host'), '192.168.0.75');
    await t.enterText(field('Port'), '3014');
    await t.tap(find.byType(SwitchListTile).first);
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/grimmory {'),
    );
    expect(
      (jsonDecode(put.substring('PUT /integrations/grimmory '.length))
          as Map)['address'],
      'http://192.168.0.75:3014',
    );
  });

  testWidgets('Grimmory behind a proxy with the port left empty sends just '
      'https://host', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'gr.example.net');
    await t.enterText(field('Username'), 'aro');
    await t.enterText(field('Password'), 'pw');
    await t.tap(find.widgetWithText(FilledButton, 'Connect'));
    await t.pumpAndSettle();
    final put = server.seen.firstWhere(
      (s) => s.startsWith('PUT /integrations/grimmory {'),
    );
    expect(
      (jsonDecode(put.substring('PUT /integrations/grimmory '.length))
          as Map)['address'],
      'https://gr.example.net',
    );
  });

  testWidgets('pasting a whole Grimmory address fills the port and the '
      'switch', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'http://192.168.0.75:3014');
    await t.pump();
    expect(t.widget<TextField>(field('Host')).controller!.text, '192.168.0.75');
    expect(t.widget<TextField>(field('Port')).controller!.text, '3014');
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
      isFalse,
    );
  });

  testWidgets('needs signing in again: the warning, prefilled, empty password, '
      'Sign in', (t) async {
    server.status = {...connectedStatus(), 'needs_login': true};
    await show(t);
    expect(find.textContaining('needs your password again'), findsOneWidget);
    // the saved address is shown split: the host, no port, HTTPS on
    expect(
      t.widget<TextField>(field('Host')).controller!.text,
      'grimmory.example.org',
    );
    expect(t.widget<TextField>(field('Port')).controller!.text, '');
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
      isTrue,
    );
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
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(server.seen, isEmpty);
  });

  testWidgets('a server that cannot read the connection says so in a plain '
      'sentence, keeps its own words behind Details, and can try again', (
    t,
  ) async {
    server.refuse['GET /integrations/grimmory'] = (
      502,
      'Grimmory did not answer.',
    );
    await show(t);
    expect(find.text('Could not read the connection.'), findsOneWidget);
    expect(find.text('Grimmory did not answer.'), findsNothing);
    await t.tap(find.text('Details'));
    await t.pumpAndSettle();
    expect(find.text('Grimmory did not answer.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
  });

  testWidgets('the server in offline mode says so and asks for no libraries', (
    t,
  ) async {
    server.status = {...connectedStatus(), 'offline': true};
    await show(t);
    expect(
      find.text('Offline mode: Grimmory is not contacted.'),
      findsOneWidget,
    );
    expect(server.seen.where((s) => s.contains('libraries')), isEmpty);
  });

  group('each password has an eye', () {
    bool hidden(WidgetTester t, String label) => t
        .widget<EditableText>(
          find.descendant(
            of: field(label),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;

    Future<void> showIt(WidgetTester t, String label) async {
      await t.enterText(field(label), 'hunter2');
      expect(hidden(t, label), isTrue);
      await t.tap(
        find.descendant(
          of: field(label),
          matching: find.byTooltip('Show password'),
        ),
      );
      await t.pump();
      expect(hidden(t, label), isFalse);
    }

    testWidgets('on the sign-in', (t) async {
      await show(t);
      await showIt(t, 'Password');
    });

    testWidgets('on the database setup', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      await showIt(t, 'Admin password');
    });

    testWidgets('on the sheet that removes the database login', (t) async {
      server.status = dbReadyStatus();
      await show(t);
      await t.tap(find.text('Turn off'));
      await t.pumpAndSettle();
      await showIt(t, 'Admin password');
    });
  });

  group('the database setup', () {
    Future<void> fillAndSetUp(
      WidgetTester t, {
      String admin = 'root',
      String password = 'hunter2',
    }) async {
      await t.enterText(field('Admin name'), admin);
      await t.enterText(field('Admin password'), password);
      await t.tap(find.widgetWithText(FilledButton, 'Set up'));
      await t.pumpAndSettle();
    }

    testWidgets('a server without the feature shows no section and asks '
        'nothing', (t) async {
      server.status = connectedStatus();
      await show(t, features: const {grimmoryFeature});
      expect(find.text('Faster reading'), findsNothing);
      expect(field('Admin name'), findsNothing);
    });

    testWidgets('not set up: the words and the five questions an arr app asks, '
        'all in sight, with the address starting as the Grimmory host', (
      t,
    ) async {
      server.status = dbNotSetUp();
      await show(t);
      expect(find.text('Faster reading'), findsOneWidget);
      expect(find.textContaining('Read Grimmory'), findsOneWidget);
      String typed(String label) =>
          t.widget<TextField>(field(label)).controller!.text;
      expect(typed('Database address'), 'grimmory.example.org');
      expect(typed('Port'), '3306');
      expect(typed('Database'), 'grimmory');
      expect(typed('Admin name'), isEmpty);
      expect(typed('Admin password'), isEmpty);
      // nothing hidden, and no container name guessed for anyone
      expect(find.text('Change'), findsNothing);
      expect(find.textContaining('mariadb'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Set up'), findsOneWidget);
    });

    testWidgets('Set up sends the five answers, clears the password and shows '
        'the ready login', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      await fillAndSetUp(t);
      expect(sentBody('PUT /integrations/grimmory/database'), {
        'host': 'grimmory.example.org',
        'port': 3306,
        'name': 'grimmory',
        'admin_user': 'root',
        'admin_password': 'hunter2',
      });
      expect(find.text('hunter2'), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Reading from the database'), findsOneWidget);
      expect(
        find.text(
          'tippani_ro (read-only) on grimmory.example.org:3306/grimmory',
        ),
        findsOneWidget,
      );
      expect(find.text(_Server.dbReadyWords), findsOneWidget);
      expect(find.text('Turn off'), findsOneWidget);
      expect(field('Admin password'), findsNothing);
    });

    testWidgets('the address, the port and the name are the reader\'s to '
        'change, and what is typed is what is sent', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      await t.enterText(field('Database address'), '192.168.0.75');
      await t.enterText(field('Port'), '3307');
      await t.enterText(field('Database'), 'books');
      await fillAndSetUp(t, admin: 'admin', password: 'pw');
      expect(sentBody('PUT /integrations/grimmory/database'), {
        'host': '192.168.0.75',
        'port': 3307,
        'name': 'books',
        'admin_user': 'admin',
        'admin_password': 'pw',
      });
    });

    testWidgets('a whole address typed as the database address is sent as the '
        'host alone: the database is not at the web address', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      await t.enterText(field('Database address'), 'http://192.168.0.75:3014/');
      await fillAndSetUp(t);
      expect(sentBody('PUT /integrations/grimmory/database'), {
        'host': '192.168.0.75',
        'port': 3306,
        'name': 'grimmory',
        'admin_user': 'root',
        'admin_password': 'hunter2',
      });
    });

    testWidgets('a database address the reader typed is not replaced by the '
        'guess when the screen reads the status again', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      await t.enterText(field('Database address'), 'db.internal');
      await t.tap(find.widgetWithText(CheckboxListTile, 'Comics'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(field('Database address')).controller!.text,
        'db.internal',
      );
    });

    testWidgets('the screen says it is setting up while the request runs, '
        'and the password is already gone', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      final wait = server.hold['PUT /integrations/grimmory/database'] =
          Completer<void>();
      await t.enterText(field('Admin name'), 'root');
      await t.enterText(field('Admin password'), 'hunter2');
      await t.tap(find.widgetWithText(FilledButton, 'Set up'));
      await t.pump();
      expect(find.textContaining('Setting up'), findsOneWidget);
      expect(find.text('hunter2'), findsNothing);
      wait.complete();
      await t.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets('a setup that did not work keeps the server\'s words on the '
        'screen, leaves the password empty, keeps the other answers and '
        'offers Try again', (t) async {
      const why =
          "The database setup did not work: Access denied for user 'root'. Grimmory's API is being used instead. You can try the database setup again whenever you want; it needs the administrator login again.";
      server.status = dbNotSetUp();
      server.dbFails = why;
      await show(t);
      await t.enterText(field('Database address'), 'db.internal');
      await fillAndSetUp(t, password: 'wrong');
      expect(find.text(why), findsOneWidget);
      expect(find.text('wrong'), findsNothing);
      String typed(String label) =>
          t.widget<TextField>(field(label)).controller!.text;
      expect(typed('Admin password'), isEmpty);
      expect(typed('Database address'), 'db.internal');
      expect(typed('Admin name'), 'root');
      expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);
      expect(find.text('Dismiss'), findsOneWidget);
      // it stays: nothing retries by itself, and nothing clears it
      await t.pump(const Duration(seconds: 60));
      expect(find.text(why), findsOneWidget);
      expect(
        server.seen.where(
          (s) => s.startsWith('PUT /integrations/grimmory/database'),
        ),
        hasLength(1),
      );
    });

    testWidgets('Try again after a failure sends the login again and ends '
        'the message when it works', (t) async {
      server.status = dbNotSetUp();
      server.dbFails = 'The database setup did not work: no route to host.';
      await show(t);
      await fillAndSetUp(t);
      server.dbFails = null;
      await t.enterText(field('Admin password'), 'right');
      await t.tap(find.widgetWithText(FilledButton, 'Try again'));
      await t.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);
      expect(find.textContaining('did not work'), findsNothing);
      expect(
        server.seen.where(
          (s) => s.startsWith('PUT /integrations/grimmory/database'),
        ),
        hasLength(2),
      );
    });

    testWidgets('Dismiss sends no login and clears a failed setup\'s message', (
      t,
    ) async {
      server.status = {
        ...connectedStatus(),
        'db_state': 'failed',
        'db_words': 'The database setup did not work: no route to host.',
      };
      await show(t);
      expect(find.textContaining('no route to host'), findsOneWidget);
      await t.tap(find.text('Dismiss'));
      await t.pumpAndSettle();
      expect(server.seen, contains('DELETE /integrations/grimmory/database'));
      expect(find.textContaining('no route to host'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Set up'), findsOneWidget);
    });

    testWidgets('a request the server refuses before trying is said under the '
        'password', (t) async {
      server.status = dbNotSetUp();
      server.refuse['PUT /integrations/grimmory/database'] = (
        400,
        'Enter a database administrator login: it is used once to make a read-only user and is not kept.',
      );
      await show(t);
      await t.tap(find.widgetWithText(FilledButton, 'Set up'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Enter a database administrator login'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Set up'), findsOneWidget);
    });

    testWidgets('Turn off and remove the login asks for the administrator '
        'login again and says what was removed', (t) async {
      server.status = dbReadyStatus();
      await show(t);
      await t.tap(find.text('Turn off'));
      await t.pumpAndSettle();
      expect(find.text('Turn off faster reading'), findsOneWidget);
      expect(find.text('Turn off and remove the login'), findsOneWidget);
      Finder inSheet(String label) =>
          find.descendant(of: find.byType(BottomSheet), matching: field(label));
      await t.enterText(inSheet('Admin name'), 'root');
      await t.enterText(inSheet('Admin password'), 'hunter2');
      await t.tap(find.widgetWithText(FilledButton, 'Turn off'));
      await t.pumpAndSettle();
      expect(sentBody('DELETE /integrations/grimmory/database'), {
        'admin_user': 'root',
        'admin_password': 'hunter2',
      });
      expect(find.text(_Server.dbRemovedWords), findsOneWidget);
      expect(find.text('hunter2'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Set up'), findsOneWidget);
    });

    testWidgets('Turn off only sends no login and shows the server\'s '
        'statement for removing it', (t) async {
      server.status = dbReadyStatus();
      await show(t);
      await t.tap(find.text('Turn off'));
      await t.pumpAndSettle();
      await t.tap(find.text('Turn off only'));
      await t.pumpAndSettle();
      expect(find.textContaining('stays in the database'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Admin password'), findsNothing);
      await t.tap(find.widgetWithText(FilledButton, 'Turn off'));
      await t.pumpAndSettle();
      expect(server.seen, contains('DELETE /integrations/grimmory/database'));
      // the statement for removing the login is the server's, shown once it is turned off
      expect(find.textContaining("DROP USER 'tippani_ro'"), findsOneWidget);
      expect(find.text(_Server.dbLeftWords), findsOneWidget);
    });

    testWidgets('Cancel leaves it as it was', (t) async {
      server.status = dbReadyStatus();
      await show(t);
      await t.tap(find.text('Turn off'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(server.seen.where((s) => s.startsWith('DELETE')), isEmpty);
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets('disconnecting while it is ready names the login that stays, '
        'and shows the server\'s words afterwards', (t) async {
      server.status = dbReadyStatus();
      await show(t);
      expect(
        find.textContaining('tippani_ro stays in your database'),
        findsOneWidget,
      );
      await t.tap(find.widgetWithText(OutlinedButton, 'Disconnect'));
      await t.pumpAndSettle();
      expect(find.text(_Server.dbLeftWords), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    });

    testWidgets('the section is the last thing on the connected screen, below '
        'the sending switch', (t) async {
      server.status = dbNotSetUp();
      await show(t);
      final sending = t.getTopLeft(find.byType(SwitchListTile)).dy;
      final faster = t.getTopLeft(find.text('Faster reading')).dy;
      expect(faster, greaterThan(sending));
    });
  });
}
