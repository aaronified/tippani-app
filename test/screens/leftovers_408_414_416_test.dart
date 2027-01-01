// Leftovers of issues 408, 414 and 416: what a reader sees. The server's answers are faked; everything else is the
// app's own.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/speech_models_admin_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_anthologies.dart';
import '../support/fake_console.dart';
import '../support/fake_metadata.dart';
import '../support/memory_library.dart';

/// The app on a phone 800 wide, at the board [next] presses along from the Library.
Future<void> _openBoard(
  WidgetTester t,
  int next, {
  MemoryLibrary? library,
  FakeAnthologies? anthologies,
}) async {
  t.view.physicalSize = const Size(800, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final c = AppController(store);
  await c.load();
  await t.pumpWidget(
    TippaniApp(
      controller: c,
      harness: Harness.fake(
        store,
        controller: c,
        library: library ?? MemoryLibrary(),
        anthologies: anthologies ?? FakeAnthologies(),
      ),
    ),
  );
  await t.pumpAndSettle();
  addTearDown(() => t.pumpWidget(const SizedBox()));
  await t.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Boards'),
    ),
  );
  await t.pumpAndSettle();
  for (var i = 0; i < next; i++) {
    await t.tap(find.byKey(const ValueKey('board-next')));
    await t.pumpAndSettle();
  }
}

Future<void> _show(
  WidgetTester t,
  Widget screen, {
  Size size = const Size(360, 640),
  double text = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(bottom: 48);
  t.view.viewPadding = const FakeViewPadding(bottom: 48);
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: screen));
  await t.pumpAndSettle();
}

/// Whether every letter of [word] in the text [whole] stands on one line.
bool _onOneLine(WidgetTester t, String whole, String word) {
  final paragraph = t.renderObject<RenderParagraph>(
    find.descendant(of: find.text(whole), matching: find.byType(RichText)),
  );
  final start = whole.indexOf(word);
  final tops = {
    for (final box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + word.length),
    ))
      box.top.round(),
  };
  return tops.length == 1;
}

const _caps = Capabilities(
  version: '3.23.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: {'grimmory-sync', 'speech-models'},
);

ApiClient _client() => ApiClient(
  base: Uri.parse('https://tippani.example.org/api'),
  client: MockClient((r) async {
    final p = r.url.path;
    Object answer = {
      'connected': true,
      'address': 'https://books.example.org',
      'username': 'reader',
      'last_run_at': '2026-12-20T08:15:00Z',
      'last_outcome': 'ok',
      'last_message':
          '1204 books made, 2500 joined to books you had; 1500 covers and 4000 sets of details filled in, '
          'file types set on 1200; the database said error 1045 on port 3306',
      'linked': 3704,
      'missing': 0,
    };
    if (p.endsWith('/libraries')) answer = {'libraries': <Object>[]};
    if (p.endsWith('/models/speech')) {
      answer = {
        'models': [
          for (final id in [whisperTinyId, whisperBaseId])
            {
              'id': id,
              'language': 'en',
              'size_bytes': 41000000,
              'state': 'ready',
              'files': <Object>[],
            },
        ],
      };
    }
    return http.Response(
      jsonEncode(answer),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

void main() {
  testWidgets('the anthologies search can be cleared once it has words', (
    t,
  ) async {
    final anthologies = FakeAnthologies();
    await anthologies.create('Sea poems', '');
    await anthologies.create('Hill poems', '');
    await _openBoard(t, 3, anthologies: anthologies);
    await t.enterText(find.byType(TextField), 'Sea');
    await t.pumpAndSettle();
    expect(find.text('Hill poems'), findsNothing);
    await t.tap(find.byTooltip('Clear'));
    await t.pumpAndSettle();
    expect(find.text('Hill poems'), findsOneWidget);
    expect(find.byTooltip('Clear'), findsNothing);
  });

  testWidgets('with no board, the message names the button that makes one', (
    t,
  ) async {
    final lib = MemoryLibrary();
    for (final b in await lib.boards()) {
      await lib.deleteBoard(b.id);
    }
    await lib.addQuote(const QuoteDraft(text: 'Still waters run deep.'));
    await _openBoard(t, 2, library: lib);
    expect(find.text('Manage boards'), findsOneWidget);
    await t.tap(find.text('Board'));
    await t.pumpAndSettle();
    expect(
      find.text('No boards yet. Make one with the Manage boards button.'),
      findsOneWidget,
    );
  });

  testWidgets('details and duplicates: at large text a long word of a title is '
      'not split', (t) async {
    const title = 'Overcast Morning';
    await _show(
      t,
      MetadataToolsScreen(
        service: FakeMetadata()
          ..worksList = const [
            GapWork(kind: 'book', id: 1, title: title, gaps: ['Cover']),
          ],
        admin: false,
      ),
      text: 2,
    );
    expect(_onOneLine(t, title, 'Overcast'), isTrue);
  });

  testWidgets('people and characters: at large text a long word of a name is '
      'not split', (t) async {
    const name = 'Overcast Morning';
    await _show(
      t,
      PeopleConsoleScreen(
        console: FakeConsole()
          ..peopleRows = [
            const PersonRecord(id: 1, name: name, kinds: ['author'], works: 1),
          ],
        onFilter: (_) {},
      ),
      text: 2,
    );
    expect(_onOneLine(t, name, 'Overcast'), isTrue);
  });

  testWidgets("what the web says names the sources' ids", (t) async {
    await _show(
      t,
      ReverifyReviewScreen(
        service: FakeMetadata(),
        items: const [
          ReverifyItem(
            type: 'movie',
            id: 3,
            title: 'Metropolis',
            status: 'ok',
            diffs: [
              FieldDiff(field: 'tmdb_id', stored: 0, fresh: 19),
              FieldDiff(field: 'tvdb_id', stored: 0, fresh: 20),
              FieldDiff(field: 'igdb_id', stored: 0, fresh: 21),
            ],
          ),
        ],
      ),
      size: const Size(360, 2000),
    );
    expect(find.text('TMDB id'), findsOneWidget);
    expect(find.text('TheTVDB id'), findsOneWidget);
    expect(find.text('IGDB id'), findsOneWidget);
  });

  testWidgets("a Grimmory run's counts are grouped, and its error number and "
      'port are not', (t) async {
    final c = _client();
    await _show(
      t,
      GrimmoryGatewayScreen(
        call: <T>(run) => run(GrimmoryGatewayApi(c)),
        capabilities: _caps,
        now: () => DateTime.parse('2026-12-20T08:20:00Z'),
      ),
      size: const Size(360, 2000),
    );
    expect(
      find.text(
        '1,204 books made, 2,500 joined to books you had; 1,500 covers and 4,000 sets of details filled in, '
        'file types set on 1,200; the database said error 1045 on port 3306',
      ),
      findsOneWidget,
    );
  });

  testWidgets("the speech models page's last line ends above the gesture bar", (
    t,
  ) async {
    final c = _client();
    await _show(
      t,
      SpeechModelsAdminScreen(
        call: <T>(run) => run(SpeechModelsApi(c)),
        capabilities: _caps,
        admin: true,
      ),
    );
    final last = find.textContaining('already have a model keep it');
    await t.scrollUntilVisible(last, 200);
    await t.drag(find.byType(ListView), const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(t.getRect(last).bottom, lessThanOrEqualTo(640 - 48));
  });
}
