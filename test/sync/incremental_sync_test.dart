// A sync with a server that offers the change feed (`GET /sync/changes`, Tippani ADR-0950; the app's side is
// ADR-0073): the first reads the whole library a page at a time, every later one only what changed, and the lists are
// not read at all. Driven as the app drives it, through the automatic sync's run, against the fake server speaking the
// feed's contract and the real SQLite store (the place in the feed is kept in the library's own file).
//
// This file knows the server's routes and the feed's query (`since`, `limit`), because how much a sync asks the server
// for is the thing under test and there is nothing on the screen to read it from. Its setup uses the fake server's
// own rows (`seed`, `edit`, `remove`) as the web would change them.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/library_backup.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/auto_sync.dart';
import 'package:tippani/sync/pull_sync.dart';
import 'package:tippani/sync/push_sync.dart';

import '../support/fake_server.dart';

class Rig {
  Rig(this.server, this.lib, this.controller, this.settings, this.log)
    : push = PushSync(lib, controller, log: log),
      pull = PullSync(lib, controller, log: log) {
    auto = AutoSync(push: push, pull: pull, controller: controller, log: log);
  }
  final FakeServer server;
  final SqliteLibraryStore lib;
  final AppController controller;
  final SettingsStore settings;
  final AppLog log;
  final PushSync push;
  final PullSync pull;
  late final AutoSync auto;

  /// One automatic run, as the app makes it.
  Future<PullResult> sync() async => (await auto.syncNow())!;

  String get owner => controller.owner!;
}

Future<Rig> rig({bool feed = true}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  if (feed) server.offerChangeFeed();
  final settings = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final log = AppLog();
  final controller = AppController(
    settings,
    clientFactory: server.factory,
    log: log,
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My Android phone');
  // the app asks the server what it can do when it opens; the sync reads that answer
  await controller.refresh();
  final lib = await SqliteLibraryStore.open(
    inMemoryDatabasePath,
    singleInstance: false,
  );
  addTearDown(lib.close);
  final r = Rig(server, lib, controller, settings, log);
  addTearDown(r.auto.dispose);
  return r;
}

Map<String, Object?> book(String title, {String author = 'Anon'}) => {
  'title': title,
  'author': author,
  'published_year': 1900,
  'status': '',
  'progress': 0,
  'genres': <String>[],
};

Map<String, Object?> annotation(int bookId, String quote, {String note = ''}) =>
    {
      'book_id': bookId,
      'quote': quote,
      'note': note,
      'translation': '',
      'language': 'English',
      'color': 'blue',
      'favorite': false,
      'tags': ['life'],
      'chapter': 'One',
      'location': 'p. 1',
      'character': '',
      'noted_at': '2026-11-01 10:00:00',
    };

/// A library of [books] books with [each] highlights each, on the server.
List<int> library(FakeServer s, int books, {int each = 1}) {
  final ids = <int>[];
  for (var b = 0; b < books; b++) {
    final id = s.seed('/books', book('Book $b'));
    ids.add(id);
    for (var a = 0; a < each; a++) {
      s.seed('/annotations', annotation(id, 'Line $a of book $b.'));
    }
  }
  return ids;
}

const _lists = {
  '/books',
  '/movies',
  '/annotations',
  '/dialogues',
  '/quotes',
  '/boards',
};

/// The whole-list reads the server was asked for (`?id=`, one row, is not one).
List<String> listReads(FakeServer s) => [
  for (final q in s.requests)
    if (q.method == 'GET' &&
        _lists.contains(q.url.path.replaceFirst(RegExp(r'^.*?/api'), '')) &&
        !q.url.queryParameters.containsKey('id'))
      q.url.path.replaceFirst(RegExp(r'^.*?/api'), ''),
];

/// The feed's reads that started from nothing (no `since`).
int fromScratch(FakeServer s) => s.feedReads
    .where((q) => !Uri.splitQueryString(q).containsKey('since'))
    .length;

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'the first sync reads the whole library through the feed, and no list',
    () async {
      final r = await rig();
      final books = library(r.server, 3, each: 2);
      final film = r.server.seed('/movies', {
        'title': 'Casablanca',
        'director': 'Curtiz',
        'release_year': 1942,
        'media_type': 'movie',
      });
      r.server.seed('/dialogues', {
        'movie_id': film,
        'quote': 'Here\'s looking at you, kid.',
        'note': '',
        'translation': '',
        'language': 'English',
        'color': 'yellow',
        'favorite': false,
        'tags': <String>[],
        'character': 'Rick',
        'timestamp': '',
      });
      r.server.boards.add({
        'id': 900,
        'name': 'Sayings',
        'color': 'green',
        'description': '',
        'image_path': '',
        'hidden': false,
        'pos': 0,
        'quotes': 1,
        'kind': 'plain',
        'languages': <String>[],
        'text_order': '',
      });
      r.server.seed('/quotes', {
        'quote': 'Waste not, want not.',
        'note': '',
        'translation': '',
        'language': 'English',
        'color': 'yellow',
        'favorite': false,
        'tags': <String>[],
        'speaker': '',
        'occasion': '',
        'place': '',
        'board_id': 900,
      });

      final res = await r.sync();

      expect(res.stoppedBy, isNull);
      expect(res.worksAdded, 4);
      expect(res.quotesAdded, 8);
      expect((await r.lib.works()).map((w) => w.title).toSet(), {
        'Book 0',
        'Book 1',
        'Book 2',
        'Casablanca',
      });
      final walden = (await r.lib.works()).firstWhere(
        (w) => w.title == 'Book 1',
      );
      expect(walden.serverId, books[1]);
      expect(await r.lib.countQuotes(workId: walden.id), 2);
      final saying = (await r.lib.quotes(standalone: true)).single;
      final sayings = (await r.lib.boards()).single;
      expect(sayings.name, 'Sayings');
      expect((await r.lib.quotes(boardId: sayings.id)).single.id, saying.id);
      expect(listReads(r.server), isEmpty, reason: 'no list was read');
      expect(r.server.feedReads, hasLength(1));
      expect(fromScratch(r.server), 1);
      expect(await r.lib.syncCursor(r.owner), isNotNull);
    },
  );

  test('a second sync moves only what changed, and an edit made on the web arrives', () async {
    final r = await rig();
    final ids = library(r.server, 200, each: 2);
    await r.sync();
    final first = r.server.bytesServed('/sync/changes');
    final note = r.server.created['/annotations']!.firstWhere(
      (a) => a['book_id'] == ids[57],
    );
    r.server.edit('/annotations', note['id']! as int, {'note': 'from the web'});
    r.server.served.clear();
    r.server.feedReads.clear();

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(res.quotesUpdated, 1);
    expect(
      (await r.lib.quotes()).where((q) => q.note == 'from the web'),
      hasLength(1),
    );
    expect(listReads(r.server), isEmpty);
    expect(r.server.feedReads, hasLength(1));
    expect(fromScratch(r.server), 0, reason: 'it asked from where it stopped');
    final second = r.server.bytesServed('/sync/changes');
    // one highlight and its book, against two hundred books and four hundred highlights
    expect(
      second * 100,
      lessThan(first),
      reason: '$second bytes against $first',
    );
    final served = r.server.served.map((s) => s.path).toList();
    expect(served.where((p) => p.startsWith('/covers')), isEmpty);
    // and the same again moves nothing
    r.server.served.clear();
    final again = await r.sync();
    expect(again.brought, 0);
    expect(r.server.bytesServed('/sync/changes'), lessThan(300));
  });

  test('what the web deleted goes from the phone; what the phone changed is kept and sent again', () async {
    final r = await rig();
    final ids = library(r.server, 3, each: 2);
    await r.sync();
    final rows = r.server.created['/annotations']!;
    final plain = rows[0]['id']! as int;
    final touched = rows[1]['id']! as int;
    // the reader changed one of them here
    final mine = (await r.lib.quotesByServerId(touched)).single;
    await r.lib.updateQuote(
      mine.id,
      QuoteDraft(text: mine.text, workId: mine.workId, note: 'mine'),
    );
    r.server.remove('/annotations', plain);
    r.server.remove('/annotations', touched);
    // a whole book on the web, which takes its highlights with it
    r.server.remove('/books', ids[2]);
    r.server.created['/annotations']!.removeWhere(
      (a) => a['book_id'] == ids[2],
    );
    // and one the phone never held: made and deleted on the web between two syncs
    final passing = r.server.seed('/annotations', annotation(ids[1], 'Brief.'));
    r.server.scanChanges();
    r.server.remove('/annotations', passing);
    r.server.served.clear();

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(res.relinked, 1);
    expect(res.deletedHere, 4, reason: 'a highlight, a book and its two');
    expect(await r.lib.quotesByServerId(passing), isEmpty);
    expect(await r.lib.quotesByServerId(plain), isEmpty);
    expect(
      (await r.lib.works()).map((w) => w.title),
      isNot(contains('Book 2')),
    );
    final kept = await r.lib.quote(mine.id);
    expect(kept, isNotNull, reason: 'the reader\'s change is not lost');
    expect(kept!.note, 'mine');
    expect(listReads(r.server), isEmpty);
    // the next run sends it up as new
    await r.sync();
    expect(
      r.server.created['/annotations']!.where((a) => a['note'] == 'mine'),
      hasLength(1),
    );
    expect((await r.lib.quote(mine.id))!.serverId, isNotNull);
  });

  test('a work made here and one the web made with the same title are one work, with no list read', () async {
    final r = await rig();
    library(r.server, 2);
    await r.sync();
    // offline, the reader adds Dune; meanwhile the web adds it too
    final mine = await r.lib.addWork(
      const WorkDraft(title: 'Dune', creator: 'Herbert'),
    );
    await r.lib.addQuote(
      QuoteDraft(text: 'Fear is the mind-killer.', workId: mine.id),
    );
    r.server.seed('/books', {
      ...book('Dune', author: 'Herbert'),
      'published_year': 0,
    });
    r.server.served.clear();

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(
      r.server.created['/books']!.where((b) => b['title'] == 'Dune'),
      hasLength(1),
      reason: 'not sent a second time',
    );
    expect((await r.lib.works()).where((w) => w.title == 'Dune'), hasLength(1));
    expect((await r.lib.work(mine.id))!.serverId, isNotNull);
    expect(
      r.server.created['/annotations']!.where(
        (a) => a['quote'] == 'Fear is the mind-killer.',
      ),
      hasLength(1),
    );
    expect(listReads(r.server), isEmpty, reason: 'the push read no list');
    // what the push made comes back in the feed once, and is the same rows, not new ones
    final before = (await r.lib.quotes()).length;
    await r.sync();
    expect((await r.lib.quotes()).length, before);
    expect((await r.lib.works()).length, 3);
  });

  test('a quote the feed sends twice in one run, and a work sent with each of its quotes, are written once', () async {
    final r = await rig();
    r.server.rescanEachPage = true;
    final id = r.server.seed('/books', book('Walden'));
    for (var i = 0; i < 1200; i++) {
      r.server.seed('/annotations', annotation(id, 'Line $i.'));
    }
    var edited = false;
    r.server.extra = (req, path) async {
      // after the first page, the web changes a highlight that page carried
      if (path == '/sync/changes' &&
          r.server.feedReads.length == 1 &&
          !edited) {
        edited = true;
        r.server.edit(
          '/annotations',
          r.server.created['/annotations']![3]['id']! as int,
          {'note': 'changed while paging'},
        );
      }
      return null;
    };

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(r.server.feedReads.length, greaterThan(2));
    expect((await r.lib.works()), hasLength(1));
    expect(await r.lib.countQuotes(), 1200);
    expect(
      (await r.lib.quotes()).where((q) => q.note == 'changed while paging'),
      hasLength(1),
    );
    expect(res.conflicts, isEmpty);
  });

  for (final (what, cause) in [
    ('the server\'s library is restored', (FakeServer s) => s.restoreLibrary()),
    (
      'the place is older than the deletions kept',
      (FakeServer s) => s.pruneDeletions(),
    ),
  ]) {
    test(
      'when $what the phone reads the whole library once and agrees with it',
      () async {
        final r = await rig();
        final ids = library(r.server, 4, each: 2);
        await r.sync();
        // the reader adds a quote here that has never been sent, and has no server
        final w = (await r.lib.works()).first;
        final unsent = await r.lib.addQuote(
          QuoteDraft(text: 'Only on the phone.', workId: w.id),
        );
        // the server lost a book with its highlights, as a restore of an older backup would
        r.server.remove('/books', ids[3]);
        r.server.created['/annotations']!.removeWhere(
          (a) => a['book_id'] == ids[3],
        );
        r.server.scanChanges();
        cause(r.server);
        r.server.feedReads.clear();

        final res = await r.sync();

        expect(res.stoppedBy, isNull);
        expect(fromScratch(r.server), 1, reason: 'one read from the start');
        expect(
          (await r.lib.works()).map((w) => w.title),
          isNot(contains('Book 3')),
        );
        expect(await r.lib.countQuotes(), 7);
        expect(await r.lib.quote(unsent.id), isNotNull);
        expect(
          r.server.created['/annotations']!.where(
            (a) => a['quote'] == 'Only on the phone.',
          ),
          hasLength(1),
          reason: 'and what was only here went up',
        );
        expect(listReads(r.server), isEmpty);
        r.server.feedReads.clear();
        await r.sync();
        expect(fromScratch(r.server), 0, reason: 'once, not every time');
      },
    );
  }

  test('a server that comes back nearly empty after a restore is not taken as the reader deleting everything', () async {
    final r = await rig();
    final ids = library(r.server, 12);
    await r.sync();
    for (final id in ids.skip(1)) {
      r.server.remove('/books', id);
    }
    r.server.created['/annotations']!.removeWhere(
      (a) => a['book_id'] != ids[0],
    );
    r.server.scanChanges();
    r.server.restoreLibrary();

    final res = await r.sync();

    expect(res.heldBack, greaterThan(0));
    expect(await r.lib.works(), hasLength(12), reason: 'nothing was removed');
    expect(await r.lib.countQuotes(), 12);
  });

  test('a read from the start that the guard held back keeps no place, so the next sync looks again', () async {
    final r = await rig();
    final ids = library(r.server, 12);
    await r.sync();
    expect(await r.lib.syncCursor(r.owner), isNotNull);
    // the server is restored from a backup that holds one book of twelve
    final books = r.server.created['/books']!;
    final notes = r.server.created['/annotations']!;
    final lostBooks = [...books.where((b) => b['id'] != ids[0])];
    final lostNotes = [...notes.where((a) => a['book_id'] != ids[0])];
    books.removeWhere(lostBooks.contains);
    notes.removeWhere(lostNotes.contains);
    r.server.scanChanges();
    r.server.restoreLibrary();

    var res = await r.sync();
    expect(res.heldBack, greaterThan(0));
    expect(
      await r.lib.syncCursor(r.owner),
      isNull,
      reason: 'a place would hide what was held back from every later sync',
    );

    r.server.feedReads.clear();
    res = await r.sync();
    expect(
      fromScratch(r.server),
      1,
      reason: 'the next sync reads it all again',
    );
    expect(res.heldBack, greaterThan(0), reason: 'and decides again');
    expect(await r.lib.works(), hasLength(12));
    expect(await r.lib.syncCursor(r.owner), isNull);

    // the owner puts the right backup back: the next read from the start finds everything and keeps its place
    books.addAll(lostBooks);
    notes.addAll(lostNotes);
    r.server.feedReads.clear();
    res = await r.sync();
    expect(res.heldBack, 0);
    expect(res.stoppedBy, isNull);
    expect(fromScratch(r.server), 1);
    expect(await r.lib.syncCursor(r.owner), isNotNull);
    expect(await r.lib.works(), hasLength(12));
    expect(await r.lib.countQuotes(), 12);
    r.server.feedReads.clear();
    await r.sync();
    expect(
      fromScratch(r.server),
      0,
      reason: 'and from then on reads what changed',
    );
  });

  test(
    'boards the guard held back on a read from the start keep no place either',
    () async {
      final r = await rig();
      library(r.server, 2);
      for (final (i, name) in [
        'Proverbs',
        'Jokes',
        'Riddles',
        'Toasts',
      ].indexed) {
        r.server.boards.add({
          'id': 901 + i,
          'name': name,
          'color': 'yellow',
          'description': '',
          'image_path': '',
          'hidden': false,
          'pos': i,
          'quotes': 0,
          'kind': 'plain',
          'languages': <String>[],
          'text_order': '',
        });
      }
      await r.sync();
      expect(await r.lib.boards(), hasLength(4));
      // a restore that lost three boards of four, and nothing else
      r.server.boards.removeRange(1, 4);
      r.server.scanChanges();
      r.server.restoreLibrary();

      await r.sync();

      expect(await r.lib.boards(), hasLength(4), reason: 'none removed');
      expect(await r.lib.syncCursor(r.owner), isNull);
    },
  );

  test(
    'a server without the feed is synced by reading every list, as before',
    () async {
      for (final protocol in [null, 2]) {
        final r = await rig(feed: false);
        if (protocol != null) {
          // a feed of a shape this build does not read
          r.server.offerChangeFeed(protocol: protocol);
          await r.controller.refresh();
        }
        library(r.server, 2);
        final res = await r.sync();
        expect(res.stoppedBy, isNull);
        expect(await r.lib.works(), hasLength(2));
        expect(r.server.feedReads, isEmpty);
        expect(listReads(r.server), containsAll(['/books', '/annotations']));
      }
    },
  );

  test(
    'another account, or another server, never reads from this one\'s place',
    () async {
      final r = await rig();
      library(r.server, 2);
      await r.sync();
      r.server.feedReads.clear();
      // the same phone, paired again as someone else on the same server
      r.server
        ..code = 'WXYZ6789'
        ..username = 'bob';
      await r.controller.pair('WXYZ6789', 'My Android phone');
      await r.sync();
      expect(fromScratch(r.server), 1);
      // and at another address
      r.server.feedReads.clear();
      await r.settings.setServerUrl('https://elsewhere.example.org');
      await r.sync();
      expect(fromScratch(r.server), 1);
    },
  );

  test('unpairing forgets the place, and so does restoring the library from a backup', () async {
    final r = await rig();
    // the app's own wiring: what is forgotten with the pairing
    Harness.open(r.settings, r.controller, library: r.lib);
    library(r.server, 2);
    await r.sync();
    final owner = r.owner;
    expect(await r.lib.syncCursor(owner), isNotNull);
    await r.controller.unpair();
    expect(await r.lib.syncCursor(owner), isNull);

    r.server.code = 'WXYZ6789';
    await r.controller.pair('WXYZ6789', 'My Android phone');
    await r.sync();
    expect(await r.lib.syncCursor(owner), isNotNull);
    final backup = LibraryBackup(r.lib);
    await backup.restore(await backup.export());
    expect(await r.lib.syncCursor(owner), isNull);
    r.server.feedReads.clear();
    await r.sync();
    expect(fromScratch(r.server), 1);
    expect(await r.lib.works(), hasLength(2), reason: 'no copies of anything');
    expect(await r.lib.countQuotes(), 2);
  });

  test('a page that is not written keeps the place before it, and the next sync takes up from there', () async {
    final r = await rig();
    final ids = library(r.server, 2);
    await r.sync();
    final before = await r.lib.syncCursor(r.owner);
    // the reader changes a highlight here; the web changes something the phone does not compare on the same row, so
    // the feed's page carries it and the phone's change goes up from that page, and the server refuses to answer
    final q = (await r.lib.quotes()).first;
    await r.lib.updateQuote(
      q.id,
      QuoteDraft(text: q.text, workId: q.workId, note: 'here'),
    );
    r.server.edit('/annotations', q.serverId!, {'reviewed_at': '2026-12-01'});
    r.server.failUpdatesWith = 503;

    final res = await r.sync();

    expect(res.stoppedBy, isNotNull);
    expect(await r.lib.syncCursor(r.owner), before);
    r.server.failUpdatesWith = null;
    r.server.feedReads.clear();
    final again = await r.sync();
    expect(again.stoppedBy, isNull);
    expect(again.quotesSent, 1);
    expect(r.server.row('/annotations', q.serverId!)['note'], 'here');
    expect(fromScratch(r.server), 0);
    expect(await r.lib.syncCursor(r.owner), isNot(before));
    expect(ids, hasLength(2));
  });

  test('a run of pages that stops part way keeps every page before it, and a read from the start begins again', () async {
    final r = await rig();
    library(r.server, 1300);
    // the first read from the start stops on its third page
    r.server
      ..failFeedWith = 502
      ..failFeedAfter = 2;
    var res = await r.sync();
    expect(res.stoppedBy, isNotNull);
    expect(
      await r.lib.syncCursor(r.owner),
      isNull,
      reason: 'no place until the whole library is in',
    );
    r.server.failFeedWith = null;
    r.server.feedReads.clear();
    res = await r.sync();
    expect(res.stoppedBy, isNull);
    expect(fromScratch(r.server), 1);
    expect(await r.lib.works(), hasLength(1300));
    expect(await r.lib.countQuotes(), 1300);

    // later, 1,100 new highlights; the second of their pages fails
    final id = r.server.created['/books']!.first['id']! as int;
    for (var i = 0; i < 1100; i++) {
      r.server.seed('/annotations', annotation(id, 'New $i.'));
    }
    r.server.feedReads.clear();
    r.server
      ..failFeedWith = 502
      ..failFeedAfter = 1;
    res = await r.sync();
    expect(res.stoppedBy, isNotNull);
    final kept = await r.lib.syncCursor(r.owner);
    expect(
      await r.lib.countQuotes(),
      1300 + 500,
      reason: 'the first page is in',
    );
    r.server.failFeedWith = null;
    r.server.feedReads.clear();
    res = await r.sync();
    expect(res.stoppedBy, isNull);
    expect(
      Uri.splitQueryString(r.server.feedReads.first)['since'],
      kept,
      reason: 'it went on from the page it had written',
    );
    expect(await r.lib.countQuotes(), 2400);
  });

  test('a change made here goes up, and one made on both sides is offered, and offered again until settled', () async {
    final r = await rig();
    final ids = library(r.server, 2);
    await r.sync();
    final w = (await r.lib.works()).firstWhere((w) => w.serverId == ids[0]);
    await r.lib.updateWork(
      w.id,
      WorkDraft(title: 'Book 0, revised', creator: w.creator, year: w.year),
    );
    final q = (await r.lib.quotesByServerId(
      r.server.created['/annotations']!.firstWhere(
            (a) => a['book_id'] == ids[1],
          )['id']!
          as int,
    )).single;
    await r.lib.updateQuote(
      q.id,
      QuoteDraft(
        text: q.text,
        workId: q.workId,
        note: 'phone',
        tags: q.tags,
        color: q.color,
      ),
    );
    r.server.edit('/annotations', q.serverId!, {'note': 'web'});
    r.server.served.clear();

    var res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(res.worksSent, 1);
    expect(r.server.row('/books', ids[0])['title'], 'Book 0, revised');
    expect(res.conflicts.map((c) => c.localId), [q.id]);
    expect(listReads(r.server), isEmpty);
    // the server's row of the clash does not come again, and the clash is still found
    res = await r.sync();
    expect(res.conflicts.map((c) => c.localId), [q.id]);
    expect(res.worksSent, 0, reason: 'what went up is agreed');
    expect(
      await r.auto.resolve(res.conflicts.single, ConflictSide.phone),
      isNull,
    );
    res = await r.sync();
    expect(res.conflicts, isEmpty);
    expect(r.server.row('/annotations', q.serverId!)['note'], 'phone');
  });

  test('boards: one deleted on the web goes, one made here goes up, and a quote moved here is sent', () async {
    final r = await rig();
    Map<String, Object?> board(int id, String name) => {
      'id': id,
      'name': name,
      'color': 'yellow',
      'description': '',
      'image_path': '',
      'hidden': false,
      'pos': 0,
      'quotes': 0,
      'kind': 'plain',
      'languages': <String>[],
      'text_order': '',
    };
    r.server.boards
      ..add(board(901, 'Proverbs'))
      ..add(board(902, 'Jokes'))
      ..add(board(903, 'Old'));
    final sid = r.server.seed('/quotes', {
      'quote': 'A stitch in time.',
      'note': '',
      'translation': '',
      'language': 'English',
      'color': 'yellow',
      'favorite': false,
      'tags': <String>[],
      'speaker': '',
      'occasion': '',
      'place': '',
      'board_id': 901,
    });
    await r.sync();
    expect((await r.lib.boards()).map((b) => b.name).toSet(), {
      'Proverbs',
      'Jokes',
      'Old',
    });

    r.server.boards.removeWhere((b) => b['id'] == 903);
    await r.lib.addBoard('Mine');
    final jokes = (await r.lib.boards()).firstWhere((b) => b.name == 'Jokes');
    final q = (await r.lib.quotesByServerId(sid)).single;
    await r.lib.setQuoteBoard(q.id, jokes.id);
    await r.lib.renameBoard(
      (await r.lib.boards()).firstWhere((b) => b.name == 'Proverbs').id,
      'Sayings',
    );

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect((await r.lib.boards()).map((b) => b.name).toSet(), {
      'Sayings',
      'Jokes',
      'Mine',
    });
    expect(r.server.boards.map((b) => b['name']).toSet(), {
      'Sayings',
      'Jokes',
      'Mine',
    });
    expect(r.server.row('/quotes', sid)['board_id'], 902);
    expect(listReads(r.server), isEmpty);
  });

  test('an audio time set here on a quote nobody else changed goes up on the next sync, and again after a failed send', () async {
    final r = await rig();
    r.server.features.add(quoteAudioFeature);
    await r.controller.refresh();
    library(r.server, 3);
    await r.sync();
    final q = (await r.lib.quotes()).first;
    const time = QuoteAudio(start: 61.5, itemId: 'li_walden');
    // the time and nothing else: the words and every field that syncs are as they were
    await r.lib.updateQuote(
      q.id,
      QuoteDraft(
        text: q.text,
        workId: q.workId,
        translation: q.translation,
        language: q.language,
        speaker: q.speaker,
        chapter: q.chapter,
        location: q.location,
        note: q.note,
        color: q.color,
        favorite: q.favorite,
        notedAt: q.notedAt,
        source: q.source,
        tags: q.tags,
        audio: time,
      ),
    );
    r.server.failUpdatesWith = 503;

    var res = await r.sync();
    expect(res.stoppedBy, isNotNull, reason: 'the server would not take it');
    expect(r.server.row('/annotations', q.serverId!)['audio'], isNull);

    r.server.failUpdatesWith = null;
    res = await r.sync();
    expect(res.stoppedBy, isNull);
    expect(r.server.row('/annotations', q.serverId!)['audio'], time.toJson());
    expect(res.conflicts, isEmpty);
    expect(listReads(r.server), isEmpty);

    // once the server holds it, a sync asks nothing more about that quote
    r.server.requests.clear();
    r.server.updated.clear();
    await r.sync();
    expect(r.server.updated, isEmpty);
    expect(
      r.server.requests.where((q) => q.url.queryParameters.containsKey('id')),
      isEmpty,
    );
  });

  test('many rows changed here are compared by reading the list a page at a time, a few by one call each', () async {
    final r = await rig();
    library(r.server, 300);
    await r.sync();
    final quotes = (await r.lib.quotes()).take(40).toList();
    for (final q in quotes) {
      await r.lib.updateQuote(
        q.id,
        QuoteDraft(
          text: q.text,
          workId: q.workId,
          note: 'here ${q.serverId}',
          tags: q.tags,
          color: q.color,
        ),
      );
    }
    final works = (await r.lib.works()).take(10).toList();
    for (final w in works) {
      await r.lib.updateWork(
        w.id,
        WorkDraft(
          title: '${w.title}, revised',
          creator: w.creator,
          year: w.year,
        ),
      );
    }
    r.server.requests.clear();

    var res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(res.quotesSent, 40);
    expect(res.worksSent, 10);
    for (final q in quotes) {
      expect(
        r.server.row('/annotations', q.serverId!)['note'],
        'here ${q.serverId}',
      );
    }
    for (final w in works) {
      expect(
        r.server.row('/books', w.serverId!)['title'],
        '${w.title}, revised',
      );
    }
    List<String> reads(String route) => [
      for (final q in r.server.requests)
        if (q.method == 'GET' && q.url.path.endsWith('/api$route')) q.url.query,
    ];
    expect(reads('/annotations'), [
      'limit=1000&offset=0',
    ], reason: 'one page, not forty calls');
    expect(reads('/books'), ['limit=1000&offset=0']);

    // three the sync has not just sent (those come back in the feed with the server's echo): one call each, and no list
    final few = [
      for (final q in await r.lib.quotes())
        if (!quotes.any((x) => x.id == q.id)) q,
    ].take(3).toList();
    for (final q in few) {
      await r.lib.updateQuote(
        q.id,
        QuoteDraft(
          text: q.text,
          workId: q.workId,
          note: 'again',
          tags: q.tags,
          color: q.color,
        ),
      );
    }
    r.server.requests.clear();
    res = await r.sync();
    expect(res.quotesSent, 3);
    expect(
      reads('/annotations'),
      unorderedEquals([for (final q in few) 'id=${q.serverId}']),
    );
  });

  test('a row the list skipped while it was being paged is read on its own, never taken as gone', () async {
    final r = await rig();
    library(r.server, 1100);
    await r.sync();
    final rows = r.server.created['/annotations']!;
    // the list is newest first: the row a thousand places down is the first on the second page
    final edge = rows[rows.length - 1 - 1000]['id']! as int;
    final edited = [
      (await r.lib.quotesByServerId(edge)).single,
      // and none of them the row the web deletes below
      ...(await r.lib.quotes())
          .where((q) => q.serverId != edge && q.serverId != rows.last['id'])
          .take(39),
    ];
    for (final q in edited) {
      await r.lib.updateQuote(
        q.id,
        QuoteDraft(
          text: q.text,
          workId: q.workId,
          note: 'here',
          tags: q.tags,
          color: q.color,
        ),
      );
    }
    // while the phone reads the first page, the web deletes the newest highlight: every later row moves up a place
    r.server.extra = (req, path) async {
      if (path == '/annotations' &&
          req.url.queryParameters['offset'] == '1000') {
        rows.removeLast();
      }
      return null;
    };

    final res = await r.sync();

    expect(res.stoppedBy, isNull);
    expect(res.relinked, 0, reason: 'nothing was taken for gone');
    expect(res.quotesSent, 40);
    expect(r.server.row('/annotations', edge)['note'], 'here');
    expect(
      r.server.created['/annotations']!.where(
        (a) => a['quote'] == rows.firstWhere((x) => x['id'] == edge)['quote'],
      ),
      hasLength(1),
      reason: 'and it was not sent again as new',
    );
  });

  test('a first sync of ten thousand rows comes in pages and the app keeps drawing', () async {
    final r = await rig();
    library(r.server, 2000, each: 4);
    var longest = Duration.zero;
    final clock = Stopwatch()..start();
    var last = clock.elapsed;
    final beat = Timer.periodic(const Duration(milliseconds: 5), (_) {
      final now = clock.elapsed;
      if (now - last > longest) longest = now - last;
      last = now;
    });
    final res = await r.sync();
    beat.cancel();
    clock.stop();

    expect(res.stoppedBy, isNull);
    expect(await r.lib.works(), hasLength(2000));
    expect(await r.lib.countQuotes(), 8000);
    expect(r.server.feedReads.length, greaterThanOrEqualTo(20));
    expect(clock.elapsed, lessThan(const Duration(minutes: 3)));
    // Measured at about 150 ms. A page written without the event loop turning (the same sync with SQLite on this
    // isolate, `databaseFactoryFfiNoIsolate`, where a page's writes run back to back on the thread that draws) measured
    // 855 ms and fails this.
    expect(
      longest,
      lessThan(const Duration(milliseconds: 600)),
      reason: 'the longest the event loop went without a turn',
    );
  }, timeout: const Timeout(Duration(minutes: 6)));
}
