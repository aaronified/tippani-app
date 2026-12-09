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
        status = {'connected': false};
        return http.Response('', 204);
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
    Set<String> features = const {grimmoryFeature},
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

  Finder scaleButton(String label) => find.descendant(
    of: find.byType(SegmentedButton<int>),
    matching: find.text(label),
  );

  bool scaleSelected(WidgetTester t, int value) => t
      .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
      .selected
      .contains(value);

  bool pushOn(WidgetTester t) =>
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('not connected: the words, three fields and Connect, and no '
      'ratings section', (t) async {
    await show(t);
    expect(find.textContaining('Connect your Grimmory'), findsOneWidget);
    expect(find.textContaining('not stored'), findsOneWidget);
    expect(field('Server address'), findsOneWidget);
    expect(field('Username'), findsOneWidget);
    expect(field('Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
    expect(find.byType(SegmentedButton<int>), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('Connect sends address, username and password, then forgets '
      'the password and shows the connection', (t) async {
    await show(t);
    await t.enterText(field('Server address'), 'https://grimmory.example.org');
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
    await t.enterText(field('Server address'), 'https://grimmory.example.org');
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

  testWidgets('Connect is not greyed out while the request runs', (t) async {
    await show(t);
    final wait = server.hold['PUT /integrations/grimmory'] = Completer<void>();
    await t.enterText(field('Server address'), 'https://grimmory.example.org');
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
      find.text('Last sync 5 min ago: 412 books linked, 3 missing'),
      findsOneWidget,
    );
    expect(find.text('Libraries to bring in'), findsOneWidget);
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
    expect(find.textContaining('keeps every book, quote and rating'), findsOne);
  });

  testWidgets('ratings, nothing said yet: Not set is chosen, the server\'s '
      'words and the plain line show, and sending is off', (t) async {
    server.status = connectedStatus();
    await show(t);
    expect(find.text('Ratings'), findsOneWidget);
    expect(scaleSelected(t, 0), isTrue);
    expect(
      find.textContaining('public rating is shown until you say'),
      findsOne,
    );
    expect(
      find.textContaining('shows Grimmory\'s public rating'),
      findsOneWidget,
    );
    expect(pushOn(t), isFalse);
    expect(find.textContaining('Nothing is sent to Grimmory'), findsOneWidget);
    expect(find.textContaining('Audiobook ratings stay in Tippani'), findsOne);
  });

  testWidgets('a server that already counts to 10 shows 10 points chosen and '
      'says half stars map one to one', (t) async {
    server.status = connectedStatus(scale: 10, push: true);
    await show(t);
    expect(scaleSelected(t, 10), isTrue);
    expect(
      find.text('Your own Grimmory rating is read as out of 10.'),
      findsOne,
    );
    expect(find.textContaining('map one to one'), findsOneWidget);
    expect(find.textContaining('4 and a half stars is 9'), findsOneWidget);
    expect(pushOn(t), isTrue);
  });

  testWidgets('choosing 10 points changes at once, sends only the scale, and '
      'takes the server\'s words', (t) async {
    server.status = connectedStatus();
    await show(t);
    final wait = server.hold['PATCH /integrations/grimmory'] =
        Completer<void>();
    await t.tap(scaleButton('10 points'));
    await t.pump();
    // the screen shows the choice while the request is out
    expect(scaleSelected(t, 10), isTrue);
    expect(find.textContaining('map one to one'), findsOneWidget);
    wait.complete();
    await t.pumpAndSettle();
    final patch = server.seen.firstWhere(
      (s) => s.startsWith('PATCH /integrations/grimmory '),
    );
    expect(
      jsonDecode(patch.substring('PATCH /integrations/grimmory '.length)),
      {'rating_scale': 10},
    );
    expect(
      find.text('Your own Grimmory rating is read as out of 10.'),
      findsOne,
    );
    expect(scaleSelected(t, 10), isTrue);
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
    expect(
      find.text(
        'Your reading state and your book ratings are sent to Grimmory at each sync.',
      ),
      findsOneWidget,
    );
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
      find.text('The last sync did not finish: Grimmory could not be reached.'),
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
      find.text('Choose at least one Grimmory library first.'),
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

  testWidgets('needs signing in again: the warning, prefilled, empty password, '
      'Sign in', (t) async {
    server.status = {...connectedStatus(), 'needs_login': true};
    await show(t);
    expect(find.textContaining('asked you to sign in again'), findsOneWidget);
    expect(
      t.widget<TextField>(field('Server address')).controller!.text,
      'https://grimmory.example.org',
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
      find.text(
        'Your Tippani server is too old for this. Update it, then come back.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(server.seen, isEmpty);
  });

  testWidgets('a server that cannot read the connection shows its words and '
      'can try again', (t) async {
    server.refuse['GET /integrations/grimmory'] = (
      502,
      'Grimmory did not answer.',
    );
    await show(t);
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
      find.text(
        'The server is in offline mode, so it will not contact Grimmory until that is turned off.',
      ),
      findsOneWidget,
    );
    expect(server.seen.where((s) => s.contains('libraries')), isEmpty);
  });
}
