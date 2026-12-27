import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/api/abs_gateway.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/screens/abs_gateway_screen.dart';
import 'package:tippani/screens/admin_update_screen.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/speech_models_admin_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/problem_note.dart';

import '../support/fake_admin.dart';
import '../support/fake_metadata.dart';
import '../support/fake_server.dart';

/// What a reader with the app in Bengali sees where the server says why something failed, or what a sync did (A-257).
/// Every English sentence here is the server's own, copied from its source.

const _caps = Capabilities(
  version: '3.23.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: {
    'abs-gateway',
    'grimmory-sync',
    'grimmory-database',
    'speech-models',
  },
);

Future<L10n> _bengali(WidgetTester t) async {
  final bn = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: 'bn')..use('bn');
    await l.loaded;
    return l;
  }))!;
  Tr.current = bn;
  addTearDown(() => Tr.current = null);
  return bn;
}

Future<AppController> _paired(WidgetTester t) async {
  late AppController controller;
  await t.runAsync(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://tippani.example.org',
    });
    final server = FakeServer();
    controller = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
      clientFactory: server.factory,
    );
    await controller.load();
    await controller.pair('ABCD2345', 'phone');
  });
  return controller;
}

/// A server that can update itself: applying fails as [failure] says, through the app's own server call, and a check
/// made after that finds the new version running.
class _Updating extends FakeAdmin {
  _Updating(this.controller, this.failure) {
    update = const UpdateInfo(
      current: 'v3.6.0',
      latest: 'v3.7.0',
      available: true,
      canSelfUpdate: true,
    );
  }

  final AppController controller;
  final ApiException failure;
  bool applied = false;

  @override
  Future<void> applyUpdate() {
    applied = true;
    return serverCall<void>(controller, (c) async => throw failure);
  }

  @override
  Future<UpdateInfo> updateCheck() async =>
      applied ? const UpdateInfo(current: 'v3.7.0', latest: 'v3.7.0') : update;
}

/// Presses the update button and says yes, then gives the screen time to ask the server again.
Future<void> _update(WidgetTester t, ApiException failure) async {
  final admin = _Updating(await _paired(t), failure);
  await _open(
    t,
    AdminUpdateScreen(
      service: admin,
      pollEvery: const Duration(milliseconds: 10),
    ),
  );
  await t.tap(find.byType(FilledButton));
  await t.pumpAndSettle();
  await t.tap(
    find.widgetWithText(FilledButton, tx('settings.jobs.kind.update-apply')),
  );
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  expect(admin.applied, isTrue);
}

Future<void> _open(WidgetTester t, Widget screen) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bn = await _bengali(t);
  await t.pumpWidget(
    L10nScope(
      l10n: bn,
      child: MaterialApp(home: screen),
    ),
  );
  await t.pumpAndSettle();
}

http.Response _json(Object o, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(o)),
  status,
  headers: {'content-type': 'application/json'},
);

/// A server whose Grimmory or Audiobookshelf connection answers [conn], and refuses a change in [refusal].
ApiClient _client(Map<String, Object?> conn, {String? refusal}) => ApiClient(
  base: Uri.parse('https://tippani.example.org/api'),
  client: MockClient((r) async {
    if (refusal != null && r.method != 'GET') {
      return _json({'error': refusal}, 409);
    }
    if (r.url.path.endsWith('/libraries')) {
      return _json({'libraries': <Object>[]});
    }
    return _json(conn);
  }),
);

Map<String, Object?> _conn({
  String outcome = 'ok',
  String message = '',
  String db = 'not_set_up',
  String dbWords = '',
}) => {
  'connected': true,
  'address': 'https://books.example.org',
  'username': 'reader',
  'last_run_at': '2026-12-20T08:15:00Z',
  'last_outcome': outcome,
  'last_message': message,
  'linked': 3,
  'missing': 0,
  'db_state': db,
  'db_words': dbWords,
};

Widget _grimmory(ApiClient c) => GrimmoryGatewayScreen(
  call: <T>(run) => run(GrimmoryGatewayApi(c)),
  capabilities: _caps,
);

const _unreachable =
    'Grimmory did not answer. Check the address and that the server is running';

void main() {
  testWidgets("Grimmory's run summary is Bengali, its counts grouped", (
    t,
  ) async {
    await _open(
      t,
      _grimmory(
        _client(
          _conn(
            message:
                '1204 books made, 2 joined to books you had, 37 missing from Grimmory; '
                '5 covers and 4 sets of details filled in, file types set on 12; '
                'reading state: 2 taken from Grimmory, 1 sent to it; 4 ratings sent; 2 could not be done',
          ),
        ),
      ),
    );
    expect(
      find.text(
        '1,204টা বই বানানো হয়েছে, 2টা আগের বইয়ের সঙ্গে জোড়া হয়েছে; '
        '5টা কভার আর 4টার বিবরণ ভরা হয়েছে, ফাইলের ধরন বসেছে 12টায়; '
        'পড়ার অবস্থা: Grimmory থেকে 2টা নেওয়া, সেখানে 1টা পাঠানো; 4টা রেটিং পাঠানো; 2টা করা গেল না',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'why the last Grimmory sync and database setup failed is Bengali',
    (t) async {
      await _open(
        t,
        _grimmory(
          _client(
            _conn(
              outcome: 'failed',
              message: _unreachable,
              db: 'failed',
              dbWords: "The database setup did not work: Grimmory's database could not be reached (mariadb:3306: the connection was refused). Grimmory's API is being used instead. You can try the database setup again whenever you want; it needs the administrator login again.",
            ),
          ),
        ),
      );
      expect(
        find.text(
          'শেষ সিঙ্ক ব্যর্থ: Grimmory সাড়া দেয়নি। ঠিকানাটা আর সার্ভার চলছে কি না দেখে নিন',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Grimmory-র ডেটাবেসে পৌঁছানো যায়নি (mariadb:3306'),
        findsOneWidget,
      );
      expect(find.textContaining('did not'), findsNothing);
    },
  );

  testWidgets('how the database is read is Bengali', (t) async {
    await _open(
      t,
      _grimmory(
        _client(
          _conn(
            db: 'ready',
            dbWords: "Grimmory's database at mariadb:3306 is read as the read-only user tippani_ro. Anything sent back to Grimmory still goes through its API.",
          ),
        ),
      ),
    );
    expect(
      find.textContaining('mariadb:3306-এ Grimmory-র ডেটাবেস'),
      findsOneWidget,
    );
  });

  testWidgets('a refused sync is Bengali', (t) async {
    await _open(
      t,
      _grimmory(
        _client(
          _conn(),
          refusal: 'Choose at least one Grimmory library first.',
        ),
      ),
    );
    await t.tap(find.text('এখনই সিঙ্ক করুন'));
    await t.pumpAndSettle();
    expect(
      find.text('সিঙ্ক করা যায়নি: আগে অন্তত একটা Grimmory লাইব্রেরি বেছে নিন'),
      findsOneWidget,
    );
  });

  testWidgets('why the last Audiobookshelf sync failed is Bengali', (t) async {
    final c = _client(
      _conn(
        outcome: 'failed',
        message: 'Audiobookshelf took too long to answer',
      ),
    );
    await _open(
      t,
      AbsGatewayScreen(
        call: <T>(run) => run(AbsGatewayApi(c)),
        capabilities: _caps,
      ),
    );
    expect(
      find.text(
        'শেষ সিঙ্ক ব্যর্থ: Audiobookshelf সাড়া দিতে অনেক সময় নিয়েছে',
      ),
      findsOneWidget,
    );
  });

  testWidgets("why a speech model's download failed is Bengali", (t) async {
    final c = ApiClient(
      base: Uri.parse('https://tippani.example.org/api'),
      client: MockClient(
        (r) async => _json({
          'models': [
            {
              'id': whisperTinyId,
              'state': 'failed',
              'size_bytes': 1,
              'message': 'The download did not finish: the download stalled. What arrived is kept; fetch again to carry on.',
              'files': <Object>[],
            },
          ],
        }),
      ),
    );
    await _open(
      t,
      SpeechModelsAdminScreen(
        call: <T>(run) => run(SpeechModelsApi(c)),
        capabilities: _caps,
        admin: true,
        pollEvery: const Duration(minutes: 30),
      ),
    );
    expect(
      find.textContaining('ডাউনলোড শেষ হয়নি: ডাউনলোড আটকে গেছে।'),
      findsOneWidget,
    );
  });

  testWidgets('what the web says: why a work was not checked is Bengali', (
    t,
  ) async {
    await _open(
      t,
      ReverifyReviewScreen(
        service: FakeMetadata(),
        items: const [
          ReverifyItem(
            type: 'movie',
            id: 2,
            title: 'Half-Life',
            status: 'unpinned',
            error: 'IGDB has several games called exactly this — use Look up to choose one',
          ),
        ],
      ),
    );
    expect(
      find.textContaining('IGDB-তে ঠিক এই নামে একাধিক গেম আছে'),
      findsOneWidget,
    );
    expect(find.textContaining('several games'), findsNothing);
  });

  testWidgets('a call the server refuses says why in Bengali, and a screen '
      'that shows plain causes still counts it as the server\'s words', (
    t,
  ) async {
    final bn = await _bengali(t);
    final controller = await _paired(t);
    Future<ServerException> fail(String words) async {
      try {
        await serverCall<void>(
          controller,
          (c) async => throw ApiException(ApiFailure.server, words, 502),
        );
      } on ServerException catch (e) {
        return e;
      }
      throw StateError('no failure');
    }

    final known = (await t.runAsync(() => fail('book lookup failed')))!;
    expect(known.message, 'বই খোঁজা গেল না');
    expect(known.detail, 'book lookup failed');
    final unknown = (await t.runAsync(() => fail('the shelf is on fire')))!;
    expect(unknown.message, 'the shelf is on fire');

    late String cause;
    await t.pumpWidget(
      L10nScope(
        l10n: bn,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              cause = causeWords(context, known);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(cause, 'সার্ভার এটা করতে পারেনি।');
  });

  for (final (what, failure) in const [
    ('cut off', ApiException(ApiFailure.network, 'Connection closed')),
    ('too slow', ApiException(ApiFailure.timeout, 'no answer in time')),
  ]) {
    testWidgets('in Bengali, an update whose answer is $what is not taken as '
        'refused', (t) async {
      await _update(t, failure);
      expect(
        find.text(
          tx('app.admin_update.the_server_now_runs_current', {
            'current': 'v3.7.0',
          }),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('an update the server refuses says why and stops', (t) async {
    await _update(
      t,
      const ApiException(ApiFailure.server, 'write failed', 500),
    );
    expect(find.text('সেভ করা গেল না'), findsOneWidget);
    expect(
      find.text(
        tx('app.admin_update.the_server_now_runs_current', {
          'current': 'v3.7.0',
        }),
      ),
      findsNothing,
    );
  });
}
