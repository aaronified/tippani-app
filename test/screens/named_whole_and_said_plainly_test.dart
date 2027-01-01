// Leftovers of issues #391, #394 and #396: the release a failed book download names, the server log's words in the
// reader's language, the app log's times as a person reads them, and names said whole on Downloads and Find a cover.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/harness/log_screen.dart';
import 'package:tippani/harness/server_log_screen.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/cover_search_screen.dart';
import 'package:tippani/screens/listen/book_files_section.dart';
import 'package:tippani/screens/downloads_tab.dart';
import 'package:tippani/screens/listen/work_formats.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/cover_search.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

const _title =
    'Sapiens: A Brief History of Humankind and of Everything That Came Before It, Told Again';
const _author = 'Yuval Noah Harari and Alexandra Bartholomew-Winterbottom';

/// A server with none of the features the app offers: the release to name is the one that brings them all.
const _old = Capabilities(
  version: '3.16.0',
  apiRevision: 20,
  minClientRevision: 1,
  features: {},
);

class _Covers implements CoverSearch {
  @override
  bool get available => true;
  @override
  Future<List<CoverOption>> find({
    required WorkKind kind,
    String title = '',
    String creator = '',
    String isbn = '',
    int? year,
  }) async => const [
    CoverOption(url: 'https://x.test/a.jpg', source: 'Google Books'),
    CoverOption(url: 'https://x.test/b.jpg', source: 'Amazon'),
  ];
  @override
  Future<Uint8List> download(String url) async => Uint8List(0);
}

void _phone(
  WidgetTester t, {
  double scale = 1,
  Size size = const Size(360, 640),
}) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
}

Widget _app(Widget home, {ListenKit? kit, BookFiles? files}) => L10nScope(
  l10n: L10n(deviceLanguage: 'en'),
  child: ListenScope(
    kit: kit,
    editions: null,
    bookFiles: files,
    child: MaterialApp(home: home),
  ),
);

/// Whether every word of the text [finder] draws is on the screen: nothing was cut off for want of lines.
bool _whole(WidgetTester t, Finder finder) => !t
    .renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

BookFiles _noTicket(Directory dir) => BookFiles(
  ticket: (_, _) async => null,
  folder: () async => dir,
  capabilities: () => _old,
);

Directory _folder() {
  final dir = Directory.systemTemp.createTempSync('named_whole');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

void main() {
  testWidgets('a book file the server hands out nothing for names the release '
      'the greyed rows name, on Downloads', (t) async {
    final files = _noTicket(_folder());
    await t.runAsync(
      () => files.download(workId: 7, serverId: 3, format: 'PDF'),
    );
    await t.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => ListView(
              children: bookFileRows(context, const [], [
                (7, 'PDF', files.stateOf(7, 'PDF')),
              ]),
            ),
          ),
        ),
        files: files,
      ),
    );
    expect(find.textContaining('needs Tippani 3.19 or later'), findsOneWidget);
  });

  testWidgets('and in the message on the book\'s own page', (t) async {
    final files = _noTicket(_folder());
    final work = Work(
      id: 7,
      kind: WorkKind.book,
      title: 'Dune',
      creator: 'Frank Herbert',
      year: 1965,
      language: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      serverId: 3,
      details: WorkDetails.fromJson({
        'formats': [
          {'format': 'PDF', 'extension': 'pdf', 'source': 'grimmory'},
        ],
      }),
    );
    await t.pumpWidget(
      _app(
        Scaffold(body: WorkFormats(work: work, quotes: 0)),
        files: files,
      ),
    );
    await t.pumpAndSettle();
    await t.runAsync(
      () => files.download(workId: 7, serverId: 3, format: 'PDF'),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('needs Tippani 3.19 or later'), findsOneWidget);
  });

  testWidgets(
    'the test server answers what it is, unsigned, at an address with '
    '"api" in it',
    (t) async {
      final server = FakeServer();
      final client = server.factory(
        Uri.parse('https://tippani.example.org/apps/api-gateway/v2/api'),
        null,
      );
      await t.runAsync(() async {
        expect((await client.capabilities()).version, server.version);
      });
    },
  );

  testWidgets(
    'a server log that cannot be had is said in the app\'s language',
    (t) async {
      _phone(t, size: const Size(412, 915));
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      final server = FakeServer(admin: true)
        ..extra = (r, path) async => path == '/admin/logs'
            ? http.Response(jsonEncode({'error': 'locked'}), 500)
            : null;
      final controller = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await controller.pair('ABCD2345', 'phone');
      final bn = L10n(deviceLanguage: 'bn');
      await t.runAsync(() async {
        bn.use('bn');
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      final before = Tr.current;
      Tr.current = bn;
      addTearDown(() => Tr.current = before);
      await t.pumpWidget(
        L10nScope(
          l10n: bn,
          child: MaterialApp(home: ServerLogScreen(controller: controller)),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('সার্ভার তার লগ দিতে পারেনি ('),
        findsOneWidget,
      );
      expect(find.textContaining('could not give'), findsNothing);
    },
  );

  testWidgets('the app log gives each day once and a clock time a line, and '
      'shares the full stamps', (t) async {
    var now = DateTime(2026, 12, 23, 21, 4, 5);
    final log = AppLog(clock: () => now);
    log.info('first');
    log.warn('second');
    now = DateTime(2026, 12, 24, 13, 58, 58);
    log.info('third');
    var shared = '';
    await t.pumpWidget(
      MaterialApp(
        home: LogScreen(log: log, share: (text, _) async => shared = text),
      ),
    );
    final shown = t
        .widget<EditableText>(find.byType(EditableText))
        .controller
        .text;
    expect(
      shown,
      '23 December 2026\n'
      '21:04:05 [info] first\n'
      '21:04:05 [warn] second\n'
      '\n'
      '24 December 2026\n'
      '13:58:58 [info] third',
    );
    await t.tap(find.byTooltip('Share'));
    await t.pumpAndSettle();
    expect(shared, contains('2026-12-24T13:58:58 [info] third'));
  });

  testWidgets('a download\'s title and author are said whole', (t) async {
    _phone(t, scale: 1.5);
    SharedPreferences.setMockInitialValues({});
    final backend = FakeListenBackend();
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    final kit = ListenKit(abs: abs, player: player, prefs: prefs);
    await t.pumpWidget(_app(DownloadsTab(kit: kit), kit: kit));
    backend.pushDownloads([
      {
        'itemId': 'li-1',
        'title': _title,
        'author': _author,
        'state': 'done',
        'bytesDone': 100,
        'bytesTotal': 100,
        'tracks': 1,
      },
    ]);
    await t.pumpAndSettle();
    // the list of what is downloaded is under the audiobooks to browse
    await t.scrollUntilVisible(
      find.text(_author),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(_whole(t, find.text(_title)), isTrue);
    expect(_whole(t, find.text(_author)), isTrue);
  });

  testWidgets('a book file\'s title is said whole', (t) async {
    _phone(t, scale: 1.5);
    await t.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => ListView(
              children: bookFileRows(context, [
                BookFileEntry(
                  workId: 7,
                  format: 'EPUB',
                  path: '/nowhere/EPUB.epub',
                  bytes: 100,
                  work: Work(
                    id: 7,
                    kind: WorkKind.book,
                    title: _title,
                    creator: _author,
                    year: null,
                    language: '',
                    createdAt: DateTime.utc(2026),
                    updatedAt: DateTime.utc(2026),
                  ),
                ),
              ], const []),
            ),
          ),
        ),
      ),
    );
    expect(_whole(t, find.text(_title)), isTrue);
  });

  testWidgets(
    'a cover\'s source is said whole, and the pictures stay one size',
    (t) async {
      _phone(t, scale: 1.5, size: const Size(360, 900));
      final work = await MemoryLibrary().addWork(
        const WorkDraft(title: 'Emma', creator: 'Jane Austen'),
      );
      await t.pumpWidget(
        MaterialApp(
          home: CoverSearchScreen(search: _Covers(), work: work),
        ),
      );
      await t.pumpAndSettle();
      // the chips above say the sources too: the one under a picture is the last of each
      final google = find.text('Google Books').last;
      expect(_whole(t, google), isTrue);
      expect(
        t.getSize(google).height,
        greaterThan(t.getSize(find.text('Amazon').last).height * 0.9),
      );
      final pictures = find.byType(Image);
      expect(pictures, findsNWidgets(2));
      expect(t.getSize(pictures.first), t.getSize(pictures.last));
    },
  );
}
