// A work's month and day beside its year, between the phone and a server (ADR-0158; the server's ADR-0993). Against
// the real SQLite store and the fake server, made to keep a month and day as the newer server does, or to know
// nothing of them as an older one does.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/imports/markdown_import.dart';
import 'package:tippani/library/bulk_ops.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/markdown_export.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/fingerprint.dart';
import 'package:tippani/sync/pull_sync.dart';
import 'package:tippani/sync/push_sync.dart';

import '../support/fake_server.dart';

/// The fake server with the server's rules for `published_md` / `release_md`: left out of a save it is kept while the
/// year is the same, "" clears it, and a change the client names no source for is marked the reader's own. With
/// [old] it is a server that has never heard of them.
class _Server extends FakeServer {
  bool old = false;

  @override
  Future<http.Response> handle(http.Request r) async {
    final at = RegExp(r'/api/(books|movies)(/\d+)?$').firstMatch(r.url.path);
    if (at == null || (r.method != 'PUT' && r.method != 'POST')) {
      return super.handle(r);
    }
    final route = '/${at[1]}';
    final key = route == '/books' ? 'published_md' : 'release_md';
    final year = route == '/books' ? 'published_year' : 'release_year';
    final sent = jsonDecode(r.body) as Map;
    final id = at[2] == null ? null : int.parse(at[2]!.substring(1));
    final before = id == null ? const <String, Object?>{} : {...row(route, id)};
    final answer = await super.handle(r);
    if (answer.statusCode >= 300) return answer;
    final now = row(route, id ?? (jsonDecode(answer.body) as Map)['id'] as int);
    final marks = (sent['sources'] as Map?)?[key] == 'manual';
    now.remove('sources');
    if (old) {
      now.remove(key);
      now.remove('field_sources');
    } else {
      final same = before[year] == sent[year];
      final md = sent[key] ?? (same ? before[key] : '') ?? '';
      now[key] = md;
      if (marks || (id != null && md != (before[key] ?? ''))) {
        now['field_sources'] = [
          {'field': key, 'source': 'manual'},
        ];
      }
    }
    return http.Response.bytes(utf8.encode(jsonEncode(now)), answer.statusCode);
  }

  /// What the server's saves of work [id] were sent.
  List<Map<String, Object?>> saves(int id) => [
    for (final u in updated)
      if (u.path == '/books/$id') u.body,
  ];
}

Map<String, Object?> _book(String title, {int year = 1938, String? md}) => {
  'title': title,
  'author': 'Sartre',
  'published_year': year,
  'published_md': ?md,
  'published_circa': false,
  'status': '',
  'progress': 0,
  'genres': <String>[],
};

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late _Server server;
  late SqliteLibraryStore lib;
  late AppController controller;

  Future<SqliteLibraryStore> store() async {
    final s = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
    addTearDown(s.close);
    return s;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = _Server();
    controller = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
      clientFactory: server.factory,
    );
    await controller.load();
    await controller.pair('ABCD2345', 'My Android phone');
    await controller.refresh();
    lib = await store();
  });

  Future<PullResult> sync() => PullSync(lib, controller).sync();

  Future<Work> work(String title) async =>
      (await lib.works()).firstWhere((w) => w.title == title);

  /// What the reader does on the work's page: a date typed over the one there, or the day taken out.
  Future<void> byHand(String title, {int? year, required String md}) async {
    final w = await work(title);
    await lib.updateWork(
      w.id,
      w.toDraft(year: year, monthDay: md, byReader: true),
    );
  }

  test('a month and day come down with a sync, and a date changed on the phone '
      'goes up', () async {
    final id = server.seed('/books', _book('La Nausée', md: '04-14'));
    await sync();
    expect((await work('La Nausée')).monthDay, '04-14');

    server.edit('/books', id, {'published_md': '05'});
    await sync();
    expect((await work('La Nausée')).monthDay, '05');

    await byHand('La Nausée', md: '11-10');
    await sync();
    expect(server.row('/books', id)['published_md'], '11-10');
    expect((await work('La Nausée')).monthDay, '11-10');
    final sent = server.saves(id).length;
    await sync();
    expect(server.saves(id), hasLength(sent), reason: 'agreed, sent once');
  });

  test(
    'a rename on the phone leaves the server\'s month and day to the server',
    () async {
      final id = server.seed('/books', _book('La Nausée', md: '04-14'));
      await sync();
      final w = await work('La Nausée');
      await lib.updateWork(w.id, w.toDraft(title: 'Nausea'));
      await sync();
      expect(server.saves(id).single, isNot(contains('published_md')));
      expect(server.row('/books', id)['published_md'], '04-14');
    },
  );

  test('a month and day taken out on the phone is taken out on the server, as '
      'the reader\'s own', () async {
    final id = server.seed('/books', _book('La Nausée', md: '04-14'));
    await sync();
    await byHand('La Nausée', md: '');
    await sync();
    expect(server.saves(id).single['published_md'], '');
    expect(server.saves(id).single['sources'], {'published_md': 'manual'});
    expect(server.row('/books', id)['published_md'], '');
    await sync();
    expect((await work('La Nausée')).monthDay, '');
  });

  test('one the reader cleared on the server is not put back by what the phone '
      'had looked up', () async {
    final id = server.seed('/books', _book('La Nausée', md: ''));
    await sync();
    server.edit('/books', id, {
      'field_sources': [
        {'field': 'published_md', 'source': 'manual'},
      ],
    });
    final w = await work('La Nausée');
    await lib.updateWork(w.id, w.toDraft(monthDay: '04-14'));
    await sync();
    expect(server.row('/books', id)['published_md'], '');
    final held = await work('La Nausée');
    expect(held.monthDay, '');
    expect(held.monthDayMine, isTrue);
  });

  test('a looked-up one fills a server that has none, and does not replace one '
      'it has', () async {
    final empty = server.seed('/books', _book('La Nausée', md: ''));
    final full = server.seed('/books', _book('Le Mur', md: ''));
    await sync();
    for (final title in ['La Nausée', 'Le Mur']) {
      final w = await work(title);
      await lib.updateWork(w.id, w.toDraft(monthDay: '04-14'));
    }
    // the other side got one of its own before the phone synced again
    server.row('/books', full)['published_md'] = '02';
    final r = await sync();
    expect(server.row('/books', empty)['published_md'], '04-14');
    expect(server.row('/books', full)['published_md'], '02');
    expect(
      r.conflicts,
      hasLength(1),
      reason: 'the two differ: the reader says',
    );
  });

  for (final (how, feed) in const [('whole', false), ('changes only', true)]) {
    test(
      'against an older server ($how) nothing is lost and nothing fails, and '
      'the month and day go up once it is updated',
      () async {
        server.old = true;
        if (feed) {
          server.offerChangeFeed();
          await controller.refresh();
        }
        final id = server.seed('/books', _book('La Nausée'));
        await sync();
        await byHand('La Nausée', md: '04-14');
        var r = await sync();
        expect(r.conflicts, isEmpty);
        await sync();
        expect(server.saves(id), isEmpty, reason: 'nothing it could take');
        server.edit('/books', id, {'title': 'Nausea'});
        r = await sync();
        expect(r.conflicts, isEmpty);
        r = await sync();
        final held = await work('Nausea');
        expect(held.monthDay, '04-14');
        expect(held.year, 1938);
        expect(server.row('/books', id), isNot(contains('published_md')));

        server
          ..old = false
          ..edit('/books', id, {'published_md': ''});
        r = await sync();
        expect(r.conflicts, isEmpty);
        expect(server.row('/books', id)['published_md'], '04-14');
      },
    );
  }

  test('an app updated from before the month and day keeps its works, and '
      'reads theirs at the next sync', () async {
    server.offerChangeFeed();
    await controller.refresh();
    final dir = await Directory.systemTemp.createTemp('tippani-v14');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/library.db';
    final before = await SqliteLibraryStore.open(path, singleInstance: false);
    server.seed('/books', _book('La Nausée', md: '04-14'));
    await PullSync(before, controller).sync();
    // what version 14 agreed on: the same work, with no month and day in it
    final was = (await before.works()).single;
    await before.markWorkSynced(
      was.id,
      fingerprint(workFields(was, monthDay: false)),
    );
    await before.close();
    // the file as version 14 left it: no column for either
    final raw = await databaseFactory.openDatabase(path);
    await raw.execute('ALTER TABLE works DROP COLUMN month_day');
    await raw.execute('ALTER TABLE works DROP COLUMN month_day_mine');
    await raw.execute('PRAGMA user_version = 14');
    await raw.close();

    final after = await SqliteLibraryStore.open(path, singleInstance: false);
    addTearDown(after.close);
    final kept = (await after.works()).single;
    expect((kept.title, kept.year, kept.monthDay), ('La Nausée', 1938, ''));
    await PullSync(after, controller).sync();
    expect((await after.works()).single.monthDay, '04-14');
  });

  test('a work made on the phone is sent with its month and day', () async {
    await lib.addWork(
      const WorkDraft(
        title: 'La Nausée',
        kind: WorkKind.book,
        year: 1938,
        monthDay: '04-14',
      ),
    );
    await PushSync(lib, controller).push();
    final sent = server.created['/books']!.single;
    expect(sent['published_year'], 1938);
    expect(sent['published_md'], '04-14');
    await sync();
    expect((await work('La Nausée')).monthDay, '04-14');
    expect(server.saves(sent['id']! as int), isEmpty);
  });

  test('a new year takes the old month and day with it', () async {
    final id = server.seed('/books', _book('La Nausée', md: '04-14'));
    await sync();
    final w = await work('La Nausée');
    await lib.updateWork(w.id, w.toDraft(year: 1940, byReader: true));
    expect((await work('La Nausée')).monthDay, '');
    await sync();
    expect(server.row('/books', id)['published_year'], 1940);
    expect(server.row('/books', id)['published_md'], '');
  });

  for (final side in ConflictSide.values) {
    test('two dates that differ are one Year each, and the ${side.name}\'s can '
        'be picked', () async {
      final id = server.seed('/books', _book('La Nausée', md: '04-14'));
      await sync();
      await byHand('La Nausée', md: '11-10');
      server.edit('/books', id, {'published_md': '11-12'});
      final r = await sync();
      final diff = r.conflicts.single.diffs.single;
      expect(diff.label, 'Year');
      expect(diff.phone, '10 November 1938');
      expect(diff.server, '12 November 1938');
      await PullSync(lib, controller).resolve(r.conflicts.single, side);
      final want = side == ConflictSide.phone ? '11-10' : '11-12';
      expect(server.row('/books', id)['published_md'], want);
      expect((await work('La Nausée')).monthDay, want);
    });
  }

  test(
    'a backup and a Markdown export both carry the month and day, before the '
    'common era too',
    () async {
      final w = await lib.addWork(
        const WorkDraft(
          title: 'Republic',
          kind: WorkKind.book,
          year: -375,
          monthDay: '03-15',
          monthDayMine: true,
        ),
      );
      await lib.addQuote(QuoteDraft(workId: w.id, text: 'Justice.'));

      final restored = await store();
      await restored.replaceAll(
        jsonDecode(jsonEncode(await lib.exportAll())) as Map<String, Object?>,
      );
      final back = (await restored.works()).single;
      expect(back.monthDay, '03-15');
      expect(back.monthDayMine, isTrue);

      final text = libraryMarkdown(await lib.works(), await lib.quotes());
      expect(text, contains('month_day: 03-15'));
      final read = await store();
      await importMarkdown(text, read);
      final imported = (await read.works()).single;
      expect(imported.year, -375);
      expect(imported.monthDay, '03-15');
    },
  );
}
