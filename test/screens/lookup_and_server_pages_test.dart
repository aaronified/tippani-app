// The lookup screens and the server's settings pages (issue #358): what a reader sees on them. The server's answers
// are faked over HTTP; everything else is the app's own.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/abs_gateway.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/screens/abs_gateway_screen.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/speech_models_admin_screen.dart';
import 'package:tippani/screens/work_source_screen.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_metadata.dart';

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

const _account = 'alexandria.the.librarian@example.org';
const _host = 'books.a-very-long-subdomain-name.home.example.org';

/// The server's own summary of a Grimmory run, as it writes it.
const _summary =
    '3 books made, 2 joined to books you had, 37 missing from Grimmory; 5 covers and 4 sets of details filled in, '
    'file types set on 12';

Map<String, Object?> _connection() => {
  'connected': true,
  'address': 'https://$_host:8443/audiobookshelf',
  'username': _account,
  'last_run_at': '2026-12-20T08:15:00Z',
  'last_outcome': 'ok',
  'last_message': _summary,
  'linked': 1204,
  'missing': 37,
  'push': true,
  'db_state': 'ready',
  'db_host': 'books.example.org',
  'db_port': 3306,
  'db_name': 'grimmory',
  'db_user': 'tippani_ro',
};

ApiClient _client() => ApiClient(
  base: Uri.parse('https://tippani.example.org/api'),
  client: MockClient((r) async {
    final p = r.url.path;
    Object answer = _connection();
    if (p.endsWith('/libraries')) {
      answer = {
        'libraries': [
          {'id': 'l1', 'name': 'Audiobooks', 'chosen': true},
        ],
      };
    }
    if (p.endsWith('/models/speech')) {
      Map<String, Object?> model(String id, String state) => {
        'id': id,
        'language': 'en',
        'size_bytes': 41000000,
        'state': state,
        'message': '',
        'files': <Object>[],
      };
      answer = {
        'models': [
          model(whisperTinyId, 'ready'),
          model(whisperBaseId, 'failed'),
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

/// Shows [screen] on a phone [size] with a gesture bar 48 high.
Future<void> _show(
  WidgetTester t,
  Widget screen, {
  Size size = const Size(360, 2400),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(bottom: 48);
  t.view.viewPadding = const FakeViewPadding(bottom: 48);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8F4C38)),
      ),
      home: screen,
    ),
  );
  await t.pumpAndSettle();
}

Widget _abs() {
  final c = _client();
  return AbsGatewayScreen(
    call: <T>(run) => run(AbsGatewayApi(c)),
    capabilities: _caps,
    now: () => DateTime.parse('2026-12-20T08:20:00Z'),
  );
}

Widget _grimmory() {
  final c = _client();
  return GrimmoryGatewayScreen(
    call: <T>(run) => run(GrimmoryGatewayApi(c)),
    capabilities: _caps,
    now: () => DateTime.parse('2026-12-20T08:20:00Z'),
  );
}

/// The card that [of] stands on.
Element _card(WidgetTester t, Finder of) =>
    t.element(find.ancestor(of: of, matching: find.byType(SurfaceCard)).first);

/// The line a screen reader says as [words].
Finder _saidAs(String words) =>
    find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == words);

/// Every place [paragraph] starts a new line, as the two characters either side of it.
List<String> _breaks(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
  final out = <String>[];
  double? line;
  var last = '';
  for (var i = 0; i < text.length; i++) {
    if (text[i] == '\u200B') continue;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isEmpty) continue;
    final top = boxes.first.top;
    if (line != null && top > line + 1) out.add('$last|${text[i]}');
    line = top;
    last = text[i];
  }
  return out;
}

const _failed = ReverifyItem(
  type: 'movie',
  id: 2,
  title: 'Pather Panchali',
  status: 'fetch_failed',
  error: 'the source answered 503',
);

const _changed = ReverifyItem(
  type: 'book',
  id: 1,
  title: 'Walden',
  status: 'ok',
  diffs: [
    FieldDiff(field: 'description', stored: '', fresh: 'A book about a pond.'),
  ],
);

class _Sources implements WorkEditService {
  @override
  Future<List<SourceCandidate>> findSources(Work work) async => const [
    SourceCandidate(source: 'google', sourceId: 'a', title: 'First edition'),
    SourceCandidate(source: 'google', sourceId: 'b', title: 'Second edition'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('what the web says: a work that could not be checked says so, '
      'and why', (t) async {
    await _show(
      t,
      ReverifyReviewScreen(
        service: FakeMetadata(),
        items: const [_changed, _failed],
      ),
    );
    expect(
      find.text('Could not be checked: the source answered 503'),
      findsOneWidget,
    );
  });

  testWidgets('a check from the gaps list brings the work that failed along '
      'with the changes', (t) async {
    await _show(
      t,
      MetadataToolsScreen(
        service: FakeMetadata()..checkResult = const [_changed, _failed],
        admin: false,
      ),
    );
    await t.tap(find.text('Walden'));
    await t.pumpAndSettle();
    expect(find.text('Pather Panchali'), findsOneWidget);
    expect(find.textContaining('the source answered 503'), findsOneWidget);
  });

  testWidgets('what the web says: Apply has its own room and lies over no '
      'value', (t) async {
    await _show(
      t,
      ReverifyReviewScreen(service: FakeMetadata(), items: const [_changed]),
      size: const Size(360, 640),
    );
    expect(
      t.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(t.getRect(find.text('Apply 1')).top),
    );
    // and clear of the gesture bar
    expect(t.getRect(find.text('Apply 1')).bottom, lessThan(640 - 48));
  });

  testWidgets('which one is it: each result is a card, with a mark where there '
      'is no cover', (t) async {
    await _show(
      t,
      WorkSourceScreen(
        work: Work(
          id: 1,
          kind: WorkKind.book,
          title: 'Walden',
          creator: 'Henry Thoreau',
          year: 1854,
          language: 'en',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        service: _Sources(),
      ),
    );
    expect(
      _card(t, find.text('First edition')),
      isNot(_card(t, find.text('Second edition'))),
    );
    expect(find.byIcon(Ti.book2), findsNWidgets(2));
  });

  for (final (name, screen) in [
    ('Audiobookshelf', _abs),
    ('Grimmory', _grimmory),
  ]) {
    testWidgets('$name: a long account and server take a line each and break '
        'after punctuation, never in a word', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      // the test font is square and wide: room for the longest run between two marks, and no more
      await _show(t, screen(), size: const Size(440, 4000));
      final account = _saidAs(_account);
      final server = _saidAs(_host);
      expect(account, findsOneWidget);
      expect(server, findsOneWidget);
      expect(
        t.getTopLeft(server).dy,
        greaterThanOrEqualTo(t.getBottomLeft(account).dy),
      );
      for (final line in [account, server]) {
        final breaks = _breaks(
          t.renderObject<RenderParagraph>(
            find.descendant(of: line, matching: find.byType(RichText)),
          ),
        );
        expect(breaks, isNotEmpty);
        for (final b in breaks) {
          expect(b, matches(RegExp(r'^[.@_+\-]\|')), reason: 'broke at $b');
        }
      }
    });

    testWidgets('$name: counts are grouped, the groups are a card each, and '
        'the line under the buttons names Disconnect', (t) async {
      await _show(t, screen());
      expect(find.textContaining('1,204 linked, 37 missing'), findsOneWidget);
      expect(find.textContaining('Disconnecting keeps'), findsOneWidget);
      final connection = _card(t, find.text('Sync now'));
      expect(_card(t, find.text('Disconnect')), connection);
      expect(_card(t, find.textContaining('1,204 linked')), connection);
      final libraries = _card(t, find.text('Libraries'));
      expect(libraries, isNot(connection));
      expect(_card(t, find.text('Audiobooks')), libraries);
    });
  }

  testWidgets('Grimmory: the run\'s summary does not say the missing count a '
      'second time', (t) async {
    await _show(t, _grimmory());
    expect(find.textContaining('37 missing'), findsOneWidget);
    expect(
      find.textContaining('2 joined to books you had; 5 covers'),
      findsOneWidget,
    );
  });

  testWidgets('Grimmory: Turn off is on the card it turns off, and the page '
      'ends clear of the gesture bar', (t) async {
    await _show(t, _grimmory(), size: const Size(360, 640));
    final list = find.byType(Scrollable).first;
    await t.scrollUntilVisible(find.text('Turn off'), 300, scrollable: list);
    final position = t.state<ScrollableState>(list).position;
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(
      _card(t, find.text('Turn off')),
      _card(t, find.text('Reading from the database')),
    );
    final card = find
        .ancestor(of: find.text('Turn off'), matching: find.byType(SurfaceCard))
        .first;
    expect(t.getRect(card).bottom, lessThanOrEqualTo(640 - 48 - 16));
  });

  testWidgets('speech models: Failed and Ready do not look alike', (t) async {
    final c = _client();
    await _show(
      t,
      SpeechModelsAdminScreen(
        call: <T>(run) => run(SpeechModelsApi(c)),
        capabilities: _caps,
        admin: true,
      ),
    );
    Color fill(String words) =>
        (t
                    .widget<DecoratedBox>(
                      find
                          .ancestor(
                            of: find.text(words),
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    double hue(Color c) => HSLColor.fromColor(c).hue;
    final failed = fill('Failed');
    final ready = fill('Ready');
    expect((hue(failed) - hue(ready)).abs(), greaterThan(60));
    expect(failed.computeLuminance(), lessThan(ready.computeLuminance() / 2));
  });
}
