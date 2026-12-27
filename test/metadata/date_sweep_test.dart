// FIND DATES (ADR-0160): the server's date sweep, started from the app's Details and duplicates screen. The reader opens
// the whole app, goes to the screen through Settings and presses what it offers. The fake server is the world: its job
// routes answer as the real ones do (Tippani ADR-0993), and its books are what a sync reads. This file knows those
// routes and the fields of a job's answer, which is what a server is to the app.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/settings_nav.dart';

Map<String, Object?> _book(int id, String title, int year) => {
  'id': id,
  'title': title,
  'author': 'Sartre',
  'published_year': year,
  'published_md': '',
  'published_circa': false,
  'status': '',
  'progress': 0,
  'genres': <String>[],
};

const _counts = {
  'filled': 1,
  'disagree': 1,
  'failed': 1,
  'none': 1,
  'unlinked': 6,
  'kept': 2,
};

/// What the sweep keeps of the works it walked.
final _lines = <Map<String, Object?>>[
  {
    'type': 'book',
    'id': 1,
    'title': 'Nausea',
    'outcome': 'filled',
    'year': 1938,
    'md': '11-10',
    'source': 'google',
  },
  {
    'type': 'book',
    'id': 2,
    'title': 'The Flies',
    'outcome': 'disagree',
    'year': 1943,
    'source': 'isbn',
    'source_year': 1947,
    'source_md': '03',
  },
  {
    'type': 'movie',
    'id': 1,
    'title': 'The Wall',
    'outcome': 'failed',
    'year': 1967,
    'problems': [
      {'source': 'tmdb', 'why': 'refused the key'},
    ],
  },
  {
    'type': 'book',
    'id': 3,
    'title': 'Intimacy',
    'outcome': 'none',
    'year': 1949,
    'asked': ['google', 'isbn'],
    'cannot': ['openlibrary'],
  },
  for (var i = 0; i < 6; i++)
    {
      'type': 'book',
      'id': 100 + i,
      'title': 'Loose leaf ${i + 1}',
      'outcome': 'unlinked',
      'year': 1950,
      if (i == 0) 'cannot': ['amazon'],
    },
];

/// The server's job queue, as far as one sweep goes: [job] is what `GET /jobs/{id}` says of it, and the test moves it
/// along.
class _Queue {
  _Queue(this.server) {
    server.extra = answer;
  }

  final FakeServer server;

  /// The sweep the server holds, or null where none was ever run.
  Map<String, Object?>? job;

  /// Whether a press is refused because the sweep is already there.
  bool twice = false;

  /// What `POST /jobs` was sent.
  final started = <String>[];

  Map<String, Object?> make(
    String state, {
    int done = 0,
    int total = 4,
    int ahead = 0,
    String error = '',
  }) => job = {
    'id': 9,
    'kind': 'dates',
    'state': state,
    'own': true,
    'done': done,
    'total': total,
    'ahead': ahead,
    'error': error,
    'created_at': DateTime(2026, 12, 27, 10).millisecondsSinceEpoch,
    if (state != 'queued' && state != 'running') ...{
      'finished_at': DateTime(2026, 12, 27, 11).millisecondsSinceEpoch,
      'counts': _counts,
    },
  };

  /// The sweep ends: it wrote the day beside Nausea's year.
  void finish() {
    make('succeeded', done: 4);
    server.created['/books']!.first['published_md'] = '11-10';
  }

  Future<http.Response?> answer(http.Request r, String path) async {
    final live = job?['state'] == 'queued' || job?['state'] == 'running';
    if (path == '/metadata/library') {
      return server.json({'books': <Object?>[], 'movies': <Object?>[]});
    }
    if (path == '/metadata/duplicates') {
      return server.json({'groups': <Object?>[]});
    }
    if (path == '/jobs' && r.method == 'POST') {
      started.add(r.body);
      if (twice) {
        return server.json({
          'error': 'That job is already running or waiting.',
          'job_id': 9,
        }, 409);
      }
      return server.json({'job': make('queued', ahead: 2)}, 202);
    }
    if (path == '/jobs') {
      final current = r.url.queryParameters['view'] == 'current';
      return server.json({
        'jobs': [if (job != null && live == current) job],
      });
    }
    if (path == '/jobs/9') return server.json({'job': job});
    if (path == '/jobs/9/result') {
      return server.json({
        'result': {..._counts, 'works': _lines},
      });
    }
    return null;
  }
}

void main() {
  late FakeServer server;
  late _Queue queue;
  late SqliteLibraryStore lib;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  /// The app, paired with a server of [version] whose one book the phone already has, on Details and duplicates.
  Future<void> open(
    WidgetTester t, {
    String version = '3.25.0',
    void Function(_Queue q)? world,
  }) async {
    t.view.physicalSize = const Size(412, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer()
      ..upToDate()
      ..version = version;
    server.created['/books'] = [_book(1, 'Nausea', 1938)];
    queue = _Queue(server);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await c.refresh();
    // the real store: it is what keeps a work's month and day
    lib = (await t.runAsync(
      () =>
          SqliteLibraryStore.open(inMemoryDatabasePath, singleInstance: false),
    ))!;
    addTearDown(lib.close);
    final harness = Harness.fake(
      store,
      controller: c,
      library: lib,
      metadata: PairedMetadataService(c),
    );
    await harness.auto!.syncNow();
    world?.call(queue);
    await t.pumpWidget(TippaniApp(controller: c, harness: harness));
    await t.pumpAndSettle();
    await openSettingsEntry(t, 'Details and duplicates');
  }

  /// A moment of a run: the app asks the server every two seconds, and a bar that goes on moving never settles.
  Future<void> tick(WidgetTester t) async {
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<String> phoneDay() async =>
      (await lib.works()).singleWhere((w) => w.title == 'Nausea').monthDay;

  testWidgets('a server older than the sweep is offered no card', (t) async {
    await open(t, version: '3.24.0');
    expect(find.byType(MetadataToolsScreen), findsOneWidget);
    expect(find.text('Missing dates'), findsNothing);
    expect(find.text('Find dates'), findsNothing);
    expect(server.requests.where((r) => r.url.path.endsWith('/jobs')), isEmpty);
  });

  testWidgets('a build that names no release is offered no card', (t) async {
    await open(t, version: 'dev');
    expect(find.text('Find dates'), findsNothing);
  });

  testWidgets('a press runs the sweep, shows how far it is and what came of '
      'it, and the new day reaches the phone', (t) async {
    await open(t);
    expect(await phoneDay(), '');
    await press(t, find.text('Find dates'));
    expect(queue.started, ['{"kind":"dates","params":{}}']);
    expect(find.text('Waiting — 2 jobs ahead'), findsOneWidget);

    queue.make('running', done: 2);
    await tick(t);
    expect(find.text('Looking up dates: 2 of 4'), findsOneWidget);
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.5,
    );
    // a second press starts nothing while one runs
    await press(t, find.text('Find dates'));
    expect(queue.started, hasLength(1));

    queue.finish();
    await tick(t);
    await t.pumpAndSettle();
    expect(await phoneDay(), '11-10', reason: 'with no sync button pressed');
    expect(
      find.text(
        '27 December 2026: 1 date filled · 1 year disagrees · 1 with no date '
        'found · 6 with nothing to ask · 2 left as you set them · 1 failed',
      ),
      findsOneWidget,
    );
    for (final words in [
      'FILLED · 1 WORK',
      'YEAR DISAGREES · 1 WORK',
      'COULD NOT FETCH · 1 WORK',
      'NO DATE FOUND · 1 WORK',
      'NO LINKED SOURCE · 6 WORKS',
      '10 November 1938, from Google Books',
      'Yours is 1943; Google Books (ISBN) says March 1947. Nothing changed.',
      'TMDB: refused the key',
      'Asked Google Books, Google Books (ISBN): no month or day',
      'Linked only to Amazon, which gives no day',
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }

    // the outcomes with nothing to be done about them draw five
    expect(find.text('Loose leaf 6'), findsNothing);
    await press(t, find.text('Show all 6'));
    expect(find.text('Loose leaf 6'), findsOneWidget);

    // a line opens the phone's copy of its work
    await press(t, find.text('Nausea'));
    await t.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('the last sweep is there on the next visit, folded', (t) async {
    await open(t, world: (q) => q.finish());
    expect(find.textContaining('1 date filled'), findsOneWidget);
    expect(find.text('10 November 1938, from Google Books'), findsNothing);
    await press(t, find.byTooltip('What the last search found'));
    expect(find.text('10 November 1938, from Google Books'), findsOneWidget);
    expect(queue.started, isEmpty);
    // it ended while nobody watched, so the phone is brought up to date
    await t.pumpAndSettle();
    expect(await phoneDay(), '11-10');
  });

  testWidgets('a sweep already under way is followed, not started again', (
    t,
  ) async {
    await open(t);
    await t.pageBack();
    await t.pumpAndSettle();
    queue.make('running', done: 1);
    await t.tap(find.text('Details and duplicates'));
    // the bar moves for as long as the run does, so there is no settling to wait for
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Looking up dates: 1 of 4'), findsOneWidget);
    queue.finish();
    await tick(t);
    await t.pumpAndSettle();
    expect(find.text('10 November 1938, from Google Books'), findsOneWidget);
    expect(queue.started, isEmpty);
  });

  testWidgets('a press the server refuses as already queued shows that run', (
    t,
  ) async {
    await open(t);
    queue
      ..twice = true
      ..make('running', done: 3);
    await press(t, find.text('Find dates'));
    await tick(t);
    expect(find.text('Looking up dates: 3 of 4'), findsOneWidget);
    expect(find.textContaining('already running'), findsNothing);
    queue.finish();
    await tick(t);
    await t.pumpAndSettle();
  });

  testWidgets('a run goes on to the phone though the screen was closed', (
    t,
  ) async {
    await open(t);
    await press(t, find.text('Find dates'));
    await t.pageBack();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(MetadataToolsScreen), findsNothing);
    queue.finish();
    await tick(t);
    await t.pumpAndSettle();
    expect(await phoneDay(), '11-10');
  });

  testWidgets('a sweep that fails says why, and can be run again', (t) async {
    await open(t);
    await press(t, find.text('Find dates'));
    queue.make('failed');
    await tick(t);
    await t.pumpAndSettle();
    expect(find.text('the search for dates failed'), findsOneWidget);
    await press(t, find.text('Find dates'));
    expect(queue.started, hasLength(2));
    queue.finish();
    await tick(t);
    await t.pumpAndSettle();
  });
}
