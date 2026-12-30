// Attaching a standalone quote to a work against a paired server (ADR-0165), as the app runs it: the move applies on
// the phone at once, is asked of the server with an Idempotency-Key (through the queue of offline changes where the
// server cannot be reached), and no sync before, during or after makes a second copy of the quote. Against the fake
// server and the real SQLite store.
//
// This file knows the server's routes (`POST /quotes/{id}/attach`, the lists, the change feed) and reads the fake's
// rows: what reaches the server, and how often, is what is under test and no screen shows it.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/auto_sync.dart';
import 'package:tippani/sync/pull_sync.dart';
import 'package:tippani/sync/push_sync.dart';
import 'package:tippani/sync/quote_attach.dart';

import '../support/fake_server.dart';

class Rig {
  Rig(this.server, this.lib, this.controller, this.settings)
    : push = PushSync(lib, controller),
      pull = PullSync(lib, controller) {
    writes = OfflineWrites(controller, settings);
    attach = QuoteAttach(
      lib,
      controller: controller,
      writes: writes,
      settings: settings,
    );
    push.moving = attach.moving;
    pull
      ..moving = attach.moving
      ..movingRow = attach.movingRow;
    auto = AutoSync(
      push: push,
      pull: pull,
      controller: controller,
      after: [writes.flush],
    );
  }

  final FakeServer server;
  final SqliteLibraryStore lib;
  final AppController controller;
  final SettingsStore settings;
  final PushSync push;
  final PullSync pull;
  late final OfflineWrites writes;
  late final QuoteAttach attach;
  late final AutoSync auto;

  Future<void> sync() async => auto.syncNow();

  Future<Work> work(String title) async =>
      (await lib.works()).firstWhere((w) => w.title == title);

  Future<Quote> quote(String words) async =>
      (await lib.quotes()).firstWhere((q) => q.text == words);

  /// The words of every quote on the phone, with the title of its work ('' for a standalone one).
  Future<List<(String, String)>> shelf() async => [
    for (final q in await lib.quotes())
      (q.text, q.workId == null ? '' : (await lib.work(q.workId!))!.title),
  ]..sort((a, b) => '$a'.compareTo('$b'));

  List<String> onServer(String path) => [
    for (final r in server.created[path] ?? const <Map<String, Object?>>[])
      r['quote']! as String,
  ];
}

const words = 'We live in a society exquisitely dependent on science.';

/// A paired phone that has synced a book and a standalone quote.
Future<Rig> rig({bool feed = true, bool able = true}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  if (feed) server.offerChangeFeed();
  if (able) server.features.add('quote-attach');
  server.seed('/books', {
    'title': 'The Demon-Haunted World',
    'author': 'Carl Sagan',
  });
  server.seed('/quotes', {
    'quote': words,
    'note': 'mine',
    'occasion': 'Preface',
    'color': 'blue',
    'tags': ['science'],
  });
  final settings = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = AppController(settings, clientFactory: server.factory);
  await controller.load();
  await controller.pair('ABCD2345', 'My Android phone');
  await controller.refresh();
  final lib = await SqliteLibraryStore.open(
    inMemoryDatabasePath,
    singleInstance: false,
  );
  addTearDown(lib.close);
  final r = Rig(server, lib, controller, settings);
  addTearDown(r.auto.dispose);
  await r.sync();
  return r;
}

const haunted = 'The Demon-Haunted World';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  for (final feed in [true, false]) {
    group(feed ? 'with the change feed' : 'reading the lists', () {
      test('with the server there, it moves at both ends and no sync brings it back', () async {
        final r = await rig(feed: feed);
        final q = await r.quote(words);

        final said = await r.attach.attach(q, await r.work(haunted));

        expect(said, isA<Attached>());
        expect(r.onServer('/quotes'), isEmpty);
        expect(r.onServer('/annotations'), [words]);
        expect(r.server.attachKeys.single, isNotEmpty);
        await r.sync();
        await r.sync();
        expect(await r.shelf(), [(words, haunted)]);
        expect(r.onServer('/annotations'), [words]);
        expect(r.onServer('/quotes'), isEmpty);
        expect(await r.lib.pendingDeletions(), isEmpty);
      });

      test('with no server it moves on the phone at once, and is sent once when there is one', () async {
        final r = await rig(feed: feed);
        r.server.unreachable = true;

        final said = await r.attach.attach(
          await r.quote(words),
          await r.work(haunted),
        );

        expect(said, isA<Attached>());
        expect(await r.shelf(), [(words, haunted)]);
        expect((await r.quote(words)).note, 'mine Preface');
        await r.sync();
        expect(await r.shelf(), [(words, haunted)]);

        r.server.unreachable = false;
        await r.sync();
        await r.sync();

        expect(r.onServer('/annotations'), [words]);
        expect(r.onServer('/quotes'), isEmpty);
        expect(r.server.attachKeys, hasLength(1));
        expect(r.server.attachKeys.single, isNotEmpty);
        expect(await r.shelf(), [(words, haunted)]);
        expect(r.writes.pending.value, 0);
      });

      test('while the server will not take it yet, a sync neither sends a copy nor brings the old one back', () async {
        final r = await rig(feed: feed);
        var busy = true;
        r.server.extra = (request, path) async =>
            busy && path.endsWith('/attach')
            ? r.server.json({'error': 'busy'}, 503)
            : null;

        await r.attach.attach(await r.quote(words), await r.work(haunted));
        // the server's row changes, so a sync reads it again
        r.server.edit(
          '/quotes',
          r.server.created['/quotes']!.single['id']! as int,
          {'note': 'changed on the web'},
        );
        await r.sync();

        expect(await r.shelf(), [(words, haunted)]);
        expect(r.onServer('/annotations'), isEmpty);
        expect(r.onServer('/quotes'), [words]);

        busy = false;
        await r.sync();
        await r.sync();
        expect(await r.shelf(), [(words, haunted)]);
        expect(r.onServer('/annotations'), [words]);
        expect(r.onServer('/quotes'), isEmpty);
      });
    });
  }

  test('what was edited offline and not yet sent goes with it', () async {
    final r = await rig();
    r.server.unreachable = true;
    final q = await r.quote(words);
    await r.lib.updateQuote(
      q.id,
      QuoteDraft(
        text: words,
        note: 'a better note',
        chapter: q.chapter,
        color: q.color,
        notedAt: q.notedAt,
        source: q.source,
        tags: q.tags,
      ),
    );

    await r.attach.attach(await r.quote(words), await r.work(haunted));
    r.server.unreachable = false;
    await r.sync();
    await r.sync();

    expect(
      r.server.created['/annotations']!.single['note'],
      'a better note Preface',
    );
    expect((await r.quote(words)).note, 'a better note Preface');
  });

  test(
    'a duplicate the server holds puts the quote back and is listed',
    () async {
      final r = await rig();
      r.server.unreachable = true;
      await r.attach.attach(await r.quote(words), await r.work(haunted));
      final book = r.server.created['/books']!.single['id'];
      r.server.seed('/annotations', {'book_id': book, 'quote': words});

      r.server.unreachable = false;
      await r.sync();
      await r.sync();

      expect(await r.shelf(), [(words, ''), (words, haunted)]);
      expect((await r.lib.quotes(standalone: true)).single.note, 'mine');
      expect(r.onServer('/quotes'), [words]);
      expect(r.writes.pending.value, 0);
      expect(r.writes.problems.value.single.path, endsWith('/attach'));
    },
  );

  test('deleted on the phone while it waits, it is deleted on the server and moved nowhere', () async {
    final r = await rig();
    r.server.unreachable = true;
    await r.attach.attach(await r.quote(words), await r.work(haunted));
    await r.lib.deleteQuote((await r.quote(words)).id);

    r.server.unreachable = false;
    await r.sync();
    await r.sync();

    expect(await r.shelf(), isEmpty);
    expect(r.onServer('/quotes'), isEmpty);
    expect(r.onServer('/annotations'), isEmpty);
  });

  test('a work the server has not been sent yet is sent first, and other changes do not wait behind it', () async {
    final r = await rig();
    r.server.unreachable = true;
    final mine = await r.lib.addWork(
      const WorkDraft(title: 'Cosmos', creator: 'Carl Sagan'),
    );
    await r.attach.attach(await r.quote(words), mine);
    r.server.unreachable = false;

    // another change made now is not held behind the one that waits for the work
    final other = await r.writes
        .write('DELETE', '/quotes/999', null, local: () async {})
        .then((v) => v.sent, onError: (Object _) => true);
    expect(other, isTrue);
    expect(r.server.attachKeys, isEmpty);

    await r.sync();
    await r.sync();

    final cosmos = r.server.created['/books']!.firstWhere(
      (b) => b['title'] == 'Cosmos',
    );
    expect(r.server.created['/annotations']!.single['book_id'], cosmos['id']);
    expect(r.onServer('/quotes'), isEmpty);
    expect(await r.shelf(), [(words, 'Cosmos')]);
  });

  test('a server without the feature is not offered it; one that had it still is when it cannot be reached', () async {
    final old = await rig(able: false);
    expect(old.attach.available, isFalse);

    final r = await rig();
    expect(r.attach.available, isTrue);
    // the app opened again where the server cannot be reached
    r.server.unreachable = true;
    final again = AppController(r.settings, clientFactory: r.server.factory);
    await again.load();
    await again.refresh();
    final later = QuoteAttach(
      r.lib,
      controller: again,
      writes: r.writes,
      settings: r.settings,
    );
    expect(later.available, isTrue);
  });
}
