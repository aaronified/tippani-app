// Attaching a standalone quote to a work against a paired server (ADR-0165), as the app runs it: the move applies on
// the phone at once, is asked of the server with an Idempotency-Key (through the queue of offline changes where the
// server cannot be reached), and no sync before, during or after makes a second copy of the quote. Against the fake
// server and the real SQLite store.
//
// This file knows the server's routes (`POST /quotes/{id}/attach`, the lists, the change feed) and reads the fake's
// rows: what reaches the server, and how often, is what is under test and no screen shows it.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/library/bulk_ops.dart' show QuoteAsDraft;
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
Future<Rig> rig({
  bool feed = true,
  bool able = true,
  Map<String, Object?> extra = const {},
  List<Map<String, Object?>> boards = const [],
}) async {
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
    ...extra,
  });
  server.boards.addAll(boards);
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

  // ---- what the reader does while a move waits, or after its answer is lost ---------------------------

  /// Moves the synced loose quote onto the book while the server cannot be reached; reachable again after.
  Future<void> moveOffline(Rig r) async {
    r.server.unreachable = true;
    await r.attach.attach(await r.quote(words), await r.work(haunted));
  }

  Future<void> syncBack(Rig r, [int times = 2]) async {
    r.server.unreachable = false;
    for (var i = 0; i < times; i++) {
      await r.sync();
    }
  }

  Map<String, Object?> moved(Rig r) => r.server.created['/annotations']!.single;

  Future<void> onePlaceBothEnds(Rig r) async {
    expect(await r.shelf(), [(words, haunted)]);
    expect(r.onServer('/annotations'), [words]);
    expect(r.onServer('/quotes'), isEmpty);
  }

  Future<void> write(Rig r, {String? note}) async {
    final q = await r.quote(words);
    await r.lib.updateQuote(q.id, q.toDraft(note: note));
  }

  for (final (said, typed, kept) in <(String, String?, String)>[
    ('a favourite', null, 'mine Preface Radio'),
    (
      'the note reworded',
      'mine Preface, I think',
      'mine Preface, I think Radio',
    ),
    (
      'words added after the note',
      'mine Preface and more',
      'mine Preface Radio and more',
    ),
    ('the note written afresh', 'all new', 'all new Radio'),
  ]) {
    test(
      '$said while the move waits keeps what only the server added',
      () async {
        final r = await rig(extra: {'medium': 'Radio'});
        await moveOffline(r);
        if (typed == null) {
          await r.lib.setFavorite((await r.quote(words)).id, true);
        } else {
          await write(r, note: typed);
        }

        await syncBack(r, 3);

        expect(moved(r)['note'], kept);
        expect((await r.quote(words)).note, kept);
        if (typed == null) {
          expect(moved(r)['favorite'], isTrue);
          expect((await r.quote(words)).favorite, isTrue);
        }
        await onePlaceBothEnds(r);
      },
    );
  }

  Future<void> pairAgain(Rig r, {String url = 'https://q.example.org'}) async {
    r.server
      ..unreachable = false
      ..tokenValid = true
      ..code = 'ABCD2345';
    if (r.controller.serverUrl != url) {
      await r.controller.connect(url, await r.controller.probe(url));
    }
    expect(
      (await r.controller.pair('ABCD2345', 'My Android phone')).ok,
      isTrue,
    );
  }

  final apart = <String, Future<void> Function(Rig r)>{
    'moved offline, then unpaired before it was sent': (r) async {
      await moveOffline(r);
      await r.controller.unpair();
    },
    'moved after unpairing': (r) async {
      await r.controller.unpair();
      await r.attach.attach(await r.quote(words), await r.work(haunted));
    },
    'moved after forgetting the server': (r) async {
      await r.controller.forget();
      await r.attach.attach(await r.quote(words), await r.work(haunted));
    },
    'moved as the server stops accepting the phone': (r) async {
      r.server.tokenValid = false;
      final said = await r.attach.attach(
        await r.quote(words),
        await r.work(haunted),
      );
      expect(said, isA<Attached>());
      expect(r.controller.paired, isFalse);
    },
  };
  for (final MapEntry(key: how, value: leave) in apart.entries) {
    test(
      '$how: pairing again moves the server\'s own, and makes no second',
      () async {
        final r = await rig();
        await leave(r);
        expect(await r.shelf(), [(words, haunted)]);
        r.server.attachKeys.clear();

        await pairAgain(r);
        // the app opened again in between changes nothing
        await r.sync();
        await r.sync();

        await onePlaceBothEnds(r);
        expect(r.server.attachKeys, hasLength(1));
        expect(r.writes.pending.value, 0);
      },
    );
  }

  test('a move owed to one account is not made as another', () async {
    final r = await rig();
    await moveOffline(r);
    await r.controller.unpair();
    r.server.username = 'bob';

    await pairAgain(r);
    await r.sync();

    expect(r.server.attachKeys, isEmpty);
    expect(r.writes.pending.value, 1);

    await r.controller.unpair();
    r.server.username = 'alice';
    await pairAgain(r);
    await r.sync();
    expect(r.server.attachKeys, hasLength(1));
  });

  for (final same in [true, false]) {
    test(
      'paired at another address, ${same ? 'the same quote is moved' : 'another quote under that number is left alone'}',
      () async {
        final r = await rig();
        await moveOffline(r);
        await r.controller.forget();
        if (!same) {
          r.server.edit(
            '/quotes',
            r.server.created['/quotes']!.single['id']! as int,
            {'quote': 'Somebody else said this.'},
          );
        }

        await pairAgain(r, url: 'https://elsewhere.example.org');
        await r.sync();
        await r.sync();
        await r.sync();

        expect(r.server.attachKeys, hasLength(same ? 1 : 0));
        expect(r.onServer('/annotations'), [words]);
        expect(
          r.onServer('/quotes'),
          same ? isEmpty : ['Somebody else said this.'],
        );
        expect(await r.shelf(), [
          if (!same) ('Somebody else said this.', ''),
          (words, haunted),
        ]);
      },
    );
  }

  for (final late in [false, true]) {
    final when = late ? ' and its key is forgotten' : '';

    /// The server moves the quote and the phone never hears.
    Future<Rig> lost() async {
      final r = await rig();
      r.server.loseAttachAnswers = 1;
      await r.attach.attach(await r.quote(words), await r.work(haunted));
      if (late) r.server.forgetAttachKeys();
      return r;
    }

    test(
      'the answer is lost$when, then the reader edits: still one quote, with the edit',
      () async {
        final r = await lost();
        await r.lib.setFavorite((await r.quote(words)).id, true);
        // the web edits the row the move made before the phone hears of it
        r.server.edit('/annotations', moved(r)['id']! as int, {
          'color': 'pink',
        });

        await syncBack(r, 3);

        await onePlaceBothEnds(r);
        expect((await r.quote(words)).favorite, isTrue);
        expect((await r.quote(words)).color, 'pink');
        expect(moved(r)['favorite'], isTrue);
        expect(moved(r)['color'], 'pink');
      },
    );

    test(
      'the answer is lost$when, then the reader deletes: it stays deleted',
      () async {
        final r = await lost();
        await r.lib.deleteQuote((await r.quote(words)).id);

        await syncBack(r, 3);

        expect(await r.shelf(), isEmpty);
        expect(r.onServer('/annotations'), isEmpty);
        expect(r.onServer('/quotes'), isEmpty);
      },
    );
  }

  test(
    'the answer is lost and a note both changed is still asked about',
    () async {
      final r = await rig();
      r.server.unreachable = true;
      await write(r, note: 'phone');
      r.server.edit(
        '/quotes',
        r.server.created['/quotes']!.single['id']! as int,
        {'note': 'web'},
      );
      r.server
        ..unreachable = false
        ..loseAttachAnswers = 1;
      await r.attach.attach(await r.quote(words), await r.work(haunted));

      await r.sync();
      await r.sync();

      expect(await r.shelf(), [(words, haunted)]);
      expect((await r.quote(words)).note, 'phone Preface');
      expect(r.auto.conflicts, hasLength(1));
    },
  );

  test('changed on both sides before the move: both are kept, and the reader is asked', () async {
    final r = await rig();
    r.server.unreachable = true;
    await write(r, note: 'phone');
    await moveOffline(r);
    r.server.edit(
      '/quotes',
      r.server.created['/quotes']!.single['id']! as int,
      {'note': 'web'},
    );

    await syncBack(r);

    expect((await r.quote(words)).note, 'phone Preface');
    expect(moved(r)['note'], 'web Preface');
    expect(r.auto.conflicts, hasLength(1));
  });

  for (final offline in [false, true]) {
    test(
      'a quote the two never agreed on stays a conflict when it is moved ${offline ? 'offline' : 'at once'}',
      () async {
        final r = await rig();
        const claim = 'Extraordinary claims.';
        r.server.seed('/quotes', {'quote': claim, 'note': 'theirs'});
        await r.lib.addQuote(const QuoteDraft(text: claim, note: 'my own'));
        await r.sync();
        expect(r.auto.conflicts, hasLength(1));

        r.server.unreachable = offline;
        await r.attach.attach(await r.quote(claim), await r.work(haunted));
        await syncBack(r);

        expect((await r.quote(claim)).note, 'my own');
        expect(r.server.created['/annotations']!.single['note'], 'theirs');
        expect(r.auto.conflicts, hasLength(1));
      },
    );
  }

  test('the standalone quote deleted on the web first: the moved one goes up as a new one', () async {
    final r = await rig();
    await moveOffline(r);
    r.server.remove(
      '/quotes',
      r.server.created['/quotes']!.single['id']! as int,
    );

    await syncBack(r, 3);

    await onePlaceBothEnds(r);
    expect(r.writes.problems.value, isEmpty);
  });

  for (final refused in [false, true]) {
    test(
      'a sync run while the request is out ${refused ? 'and then refused still hears the web' : 'makes no second copy'}',
      () async {
        final r = await rig(feed: refused);
        final out = Completer<void>(), answer = Completer<void>();
        r.server.extra = (request, path) async {
          if (path.endsWith('/attach')) {
            out.complete();
            await answer.future;
          }
          return null;
        };
        final asking = r.attach.attach(
          await r.quote(words),
          await r.work(haunted),
        );
        await out.future;
        r.server.edit(
          '/quotes',
          r.server.created['/quotes']!.single['id']! as int,
          {'note': 'from the web'},
        );
        await r.sync();
        expect(await r.lib.quotes(), hasLength(1));
        if (refused) {
          r.server.seed('/annotations', {
            'book_id': r.server.created['/books']!.single['id'],
            'quote': words,
          });
        }
        answer.complete();

        expect(await asking, refused ? isA<AlreadyOnWork>() : isA<Attached>());
        await r.sync();
        if (refused) {
          expect(
            (await r.lib.quotes(standalone: true)).single.note,
            'from the web',
          );
        } else {
          await onePlaceBothEnds(r);
        }
      },
    );
  }

  test('two moves made offline are each made', () async {
    final r = await rig(extra: {'occasion': 'Preface'});
    r.server.seed('/quotes', {'quote': 'Billions and billions.'});
    await r.sync();
    await moveOffline(r);
    await r.attach.attach(
      await r.quote('Billions and billions.'),
      await r.work(haunted),
    );

    await syncBack(r);

    expect(r.onServer('/annotations'), [words, 'Billions and billions.']);
    expect(r.onServer('/quotes'), isEmpty);
    expect(r.server.attachKeys.toSet(), hasLength(2));
  });

  test('the server\'s usual board is not written into the note', () async {
    final r = await rig(
      extra: {'board_id': 7},
      boards: [
        {
          'id': 7,
          'name': 'Commonplace',
          'color': 'yellow',
          'pos': 0,
          'kind': 'plain',
        },
      ],
    );
    expect((await r.quote(words)).boardId, isNotNull);

    await moveOffline(r);

    expect((await r.quote(words)).note, 'mine Preface');
  });

  test('deleted and undone while the move waits, it is still moved, with its history', () async {
    final r = await rig();
    await moveOffline(r);
    final gone = await r.quote(words);
    await r.lib.deleteQuote(gone.id);
    await r.lib.undeleteQuote(gone);

    await syncBack(r);

    await onePlaceBothEnds(r);
    // moved by the server, not sent as a new one: what hangs on the old row went with it
    expect(r.server.attachKeys, hasLength(1));
    expect(await r.lib.pendingDeletions(), isEmpty);
  });

  for (final occasion in ['Preface', '']) {
    test(
      'refused, the quote keeps who, where and the chapter typed meanwhile (${occasion.isEmpty ? 'no occasion' : 'an occasion'})',
      () async {
        final r = await rig(extra: {'occasion': occasion});
        await moveOffline(r);
        final q = await r.quote(words);
        await r.lib.updateQuote(
          q.id,
          q.toDraft(speaker: 'Sagan', chapter: 'Ten', location: 'p. 12'),
        );
        r.server.seed('/annotations', {
          'book_id': r.server.created['/books']!.single['id'],
          'quote': words,
        });

        await syncBack(r);

        final back = (await r.lib.quotes(standalone: true)).single;
        expect(back.speaker, 'Sagan');
        expect(back.kindFields.locator, 'p. 12');
        expect(back.location, '');
        expect(back.chapter, occasion.isEmpty ? 'Ten' : 'Preface');
        expect(back.note, occasion.isEmpty ? 'mine' : 'mine Ten');
      },
    );
  }

  test(
    'refused, a change made on the web while it waited still arrives',
    () async {
      final r = await rig();
      await moveOffline(r);
      r.server.edit(
        '/quotes',
        r.server.created['/quotes']!.single['id']! as int,
        {'note': 'from the web'},
      );
      r.server.seed('/annotations', {
        'book_id': r.server.created['/books']!.single['id'],
        'quote': words,
      });

      await syncBack(r, 3);

      expect(
        (await r.lib.quotes(standalone: true)).single.note,
        'from the web',
      );
    },
  );
}
