import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/mirror/abs_mirror.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/mirror/match.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

void main() {
  group('matching', () {
    test(
      'titles compare without case, punctuation, accents or a leading article',
      () {
        expect(normalise('The Hobbit!'), 'hobbit');
        expect(normalise('  Café  Society '), 'cafe society');
        expect(normalise('A Tale of Two Cities'), 'tale of two cities');
      },
    );

    test('the first author is compared, in any word order', () {
      expect(firstCreator('Harari, Yuval Noah'), firstCreator('Harari'));
      expect(
        firstCreator('Yuval Harari & Someone'),
        firstCreator('Harari Yuval'),
      );
      expect(firstCreator(''), '');
    });

    test('same title and author is strong, a missing author is weak, another author is none', () {
      MatchStrength m(String t, String c, String ot, String oc) =>
          matchOf(title: t, creator: c, otherTitle: ot, otherCreator: oc);
      expect(
        m('Dune', 'Frank Herbert', 'dune', 'Herbert Frank'),
        MatchStrength.strong,
      );
      expect(m('Dune', '', 'Dune', 'Frank Herbert'), MatchStrength.weak);
      expect(
        m('Dune', 'Someone Else', 'Dune', 'Frank Herbert'),
        MatchStrength.none,
      );
      expect(
        m('Dune', 'Frank Herbert', 'Emma', 'Jane Austen'),
        MatchStrength.none,
      );
      expect(m('', '', '', ''), MatchStrength.none);
    });
  });

  group('the mirror', () {
    late FakeAbs server;
    late AbsClient client;
    late MemoryLibrary library;
    late MemoryEditionStore editions;
    late AbsMirror mirror;

    setUp(() async {
      server = FakeAbs();
      client = (await connectedAbs(server)).account.client()!;
      library = MemoryLibrary();
      editions = MemoryEditionStore();
      mirror = AbsMirror(library: library, editions: editions, pageSize: 2);
    });

    test('a book becomes a work with an audio edition', () async {
      final r = await mirror.run(client, ['lib-1']);
      // the fake says it has 143 and serves its one book
      expect(r.created, 1);
      final works = await library.works();
      expect(works.single.title, 'Sapiens');
      expect(works.single.creator, 'Yuval Noah Harari');
      expect(works.single.year, 2015);
      final e = (await editions.editionsOf(works.single.id)).single;
      expect(e.type, EditionType.audio);
      expect(e.remoteId, 'li-1');
      expect(e.matchedBy, 'created');
    });

    test(
      'fills in the cover and the details from Audiobookshelf, once',
      () async {
        await mirror.run(client, ['lib-1']);
        final kept = <String>[];
        Future<String> keep(Uint8List bytes, String name) async {
          kept.add('$name:${bytes.length}');
          return 'aaaaaaaaaaaaaaaa.webp';
        }

        final left = await mirror.fillMetadata(client, keepPicture: keep);
        expect(left, 0);
        final w = (await library.works()).single;
        expect(w.cover, 'aaaaaaaaaaaaaaaa.webp');
        expect(kept, ['cover.webp:4']);
        expect(w.details.isEmpty, isFalse);
        // asked once a session: the second call has nothing to do
        await mirror.fillMetadata(client, keepPicture: keep);
        expect(kept, hasLength(1));
      },
    );

    test(
      'a book with no cover on the server keeps the details and no cover',
      () async {
        server.coverMissing = true;
        await mirror.run(client, ['lib-1']);
        var asked = 0;
        await mirror.fillMetadata(
          client,
          keepPicture: (b, n) async {
            asked++;
            return 'bbbbbbbbbbbbbbbb.webp';
          },
        );
        expect(asked, 0);
        expect((await library.works()).single.cover, '');
      },
    );

    test(
      'a picture that cannot be kept is counted and the details stay',
      () async {
        await mirror.run(client, ['lib-1']);
        await mirror.fillMetadata(
          client,
          keepPicture: (b, n) async => throw const FormatException('disk full'),
        );
        expect(mirror.failed, 1);
        expect(mirror.lastFailure, contains('disk full'));
        expect((await library.works()).single.details.isEmpty, isFalse);
        mirror.forgetTried();
        expect(mirror.failed, 0);
      },
    );

    test('a cover the work already has is not replaced', () async {
      await mirror.run(client, ['lib-1']);
      final w = (await library.works()).single;
      await library.setWorkCover(w.id, 'cccccccccccccccc.jpg');
      var asked = 0;
      await mirror.fillMetadata(
        client,
        keepPicture: (b, n) async {
          asked++;
          return 'x';
        },
      );
      expect(asked, 0);
      expect((await library.work(w.id))!.cover, 'cccccccccccccccc.jpg');
    });

    test('a second run creates nothing new', () async {
      await mirror.run(client, ['lib-1']);
      final again = await mirror.run(client, ['lib-1']);
      expect(again.created, 0);
      expect(again.alreadyThere, 1);
      expect((await library.works()), hasLength(1));
    });

    test('a book joins the work the phone already has, silently', () async {
      final mine = await library.addWork(
        const WorkDraft(title: 'sapiens', creator: 'Harari Yuval Noah'),
      );
      final r = await mirror.run(client, ['lib-1']);
      expect(r.linked, 1);
      expect(r.created, 0);
      final e = (await editions.editionsOf(mine.id)).single;
      expect(e.matchedBy, 'title_creator');
      expect(await library.works(), hasLength(1));
    });

    test(
      'unlinking makes the book a work of its own, and a re-run leaves it',
      () async {
        final mine = await library.addWork(
          const WorkDraft(title: 'sapiens', creator: 'Harari Yuval Noah'),
        );
        await library.addQuote(QuoteDraft(text: 'mine', workId: mine.id));
        await mirror.run(client, ['lib-1']);
        final book = (await client.books('lib-1')).books.single;
        final fresh = await mirror.unlink(book);
        expect(fresh, isNotNull);
        expect(fresh!.id, isNot(mine.id));
        expect(fresh.title, 'Sapiens');
        expect(await editions.editionsOf(mine.id), isEmpty);
        expect((await editions.editionsOf(fresh.id)).single.remoteId, 'li-1');
        expect((await library.quotes(workId: mine.id)).single.text, 'mine');
        final again = await mirror.run(client, ['lib-1']);
        expect(again.linked, 0);
        expect(again.created, 0);
        expect(await library.works(), hasLength(2));
      },
    );

    test(
      'a book the mirror made its own work for has nothing to unlink',
      () async {
        await mirror.run(client, ['lib-1']);
        final book = (await client.books('lib-1')).books.single;
        expect(await mirror.unlink(book), isNull);
      },
    );

    test('a same-titled book by someone else is a different work', () async {
      await library.addWork(
        const WorkDraft(title: 'Sapiens', creator: 'Not Harari'),
      );
      final r = await mirror.run(client, ['lib-1']);
      expect(r.created, 1);
      expect(await library.works(), hasLength(2));
    });

    test(
      'with no author to compare it is made, and named as a possible duplicate',
      () async {
        await library.addWork(const WorkDraft(title: 'Sapiens'));
        final r = await mirror.run(client, ['lib-1']);
        expect(r.created, 1);
        expect(r.possibleDuplicates, ['Sapiens']);
      },
    );

    test('several pages are all read', () async {
      server.moreBooks.addAll([
        FakeAbs.makeBook('b2', 'Dune', 'Frank Herbert'),
        FakeAbs.makeBook('b3', 'Emma', 'Jane Austen'),
        FakeAbs.makeBook('b4', 'Ulysses', 'James Joyce'),
      ]);
      var seen = 0;
      final r = await mirror.run(client, [
        'lib-1',
      ], onProgress: (n) => seen = n);
      expect(r.created, 4);
      expect(seen, 4);
      expect(await library.works(), hasLength(4));
    });

    test(
      'a book the source no longer lists is marked missing, and its work stays',
      () async {
        server.moreBooks.add(FakeAbs.makeBook('b2', 'Dune', 'Frank Herbert'));
        await mirror.run(client, ['lib-1']);
        server.moreBooks.clear();
        final r = await mirror.run(client, ['lib-1']);
        expect(r.missing, 1);
        final e = await editions.byRemote('abs', 'b2');
        expect(e!.state, EditionState.missing);
        expect(await library.works(), hasLength(2));
        // and it comes back when the source lists it again
        server.moreBooks.add(FakeAbs.makeBook('b2', 'Dune', 'Frank Herbert'));
        await mirror.run(client, ['lib-1']);
        expect(
          (await editions.byRemote('abs', 'b2'))!.state,
          EditionState.linked,
        );
      },
    );

    test('a run of hundreds of books writes a page at a time, and none of it counts as the reader\'s edit', () async {
      server.moreBooks.addAll([
        for (var i = 0; i < 249; i++)
          FakeAbs.makeBook('m$i', 'Book $i', 'Author $i'),
      ]);
      final big = AbsMirror(library: library, editions: editions);
      var changes = 0, updates = 0;
      final c = library.changes.listen((_) => changes++);
      final u = library.updates.listen((_) => updates++);
      final r = await big.run(client, ['lib-1']);
      await c.cancel();
      await u.cancel();
      expect(r.created, 250);
      expect(await library.works(), hasLength(250));
      expect(await editions.forSource('abs'), hasLength(250));
      expect(changes, 0, reason: 'the automatic sync is not woken per book');
      // three pages of a hundred: the screens reload three times, not two hundred and fifty
      expect(updates, 3);
    });

    test('filling hundreds of books reads the library once and writes a page at a time', () async {
      server.moreBooks.addAll([
        for (var i = 0; i < 99; i++)
          FakeAbs.makeBook('m$i', 'Book $i', 'Author $i'),
      ]);
      final big = AbsMirror(library: library, editions: editions);
      await big.run(client, ['lib-1']);
      library.reads.clear();
      var changes = 0, updates = 0, kept = 0;
      final c = library.changes.listen((_) => changes++);
      final u = library.updates.listen((_) => updates++);
      final lefts = <int>[];
      final left = await big.fillMetadata(
        client,
        limit: 800,
        keepPicture: (b, n) async =>
            '${(kept++).toString().padLeft(16, 'a')}.webp',
        onLeft: lefts.add,
      );
      await c.cancel();
      await u.cancel();
      expect(left, 0);
      expect(big.failed, 0, reason: big.lastFailure);
      final works = await library.works();
      expect(works.every((w) => w.cover.isNotEmpty), isTrue);
      expect(works.every((w) => !w.details.isEmpty), isTrue);
      expect(
        library.reads.where((r) => r == 'work'),
        isEmpty,
        reason: 'what needs a look is found in one read, not one a book',
      );
      expect(
        library.reads.where((r) => r == 'worksLackingMetadata'),
        hasLength(1),
      );
      expect(changes, 0);
      // forty a page: three writes, and the count of what waits after each
      expect(updates, 3);
      expect(lefts, [60, 20, 0]);
    });

    test('the preview counts what a run would see', () async {
      expect(await mirror.count(client, ['lib-1']), 143);
    });

    test('undo removes the works of a run that nobody touched', () async {
      final r = await mirror.run(client, ['lib-1']);
      final left = await mirror.undo(r.batchId);
      expect(left, isEmpty);
      expect(await library.works(), isEmpty);
      expect(await editions.byRemote('abs', 'li-1'), isNull);
      expect((await editions.batch(r.batchId))!.undone, isTrue);
      expect(await editions.lastBatch('abs'), isNull);
    });

    test('undo leaves a work that has a quote, and says so', () async {
      final r = await mirror.run(client, ['lib-1']);
      final w = (await library.works()).single;
      await library.addQuote(QuoteDraft(text: 'A line', workId: w.id));
      final left = await mirror.undo(r.batchId);
      expect(left, ['Sapiens']);
      expect(await library.works(), hasLength(1));
    });

    test(
      'undo unlinks a silent link but keeps the reader\'s own work',
      () async {
        final mine = await library.addWork(
          const WorkDraft(title: 'Sapiens', creator: 'Yuval Noah Harari'),
        );
        final r = await mirror.run(client, ['lib-1']);
        await mirror.undo(r.batchId);
        expect(await library.work(mine.id), isNotNull);
        expect(await editions.editionsOf(mine.id), isEmpty);
      },
    );
  });

  group('the edition store on real SQLite', () {
    setUpAll(sqfliteFfiInit);

    test('keeps editions and batches, and finds by remote id', () async {
      databaseFactory = databaseFactoryFfi;
      final s = await SqliteEditionStore.open(
        inMemoryDatabasePath,
        singleInstance: false,
      );
      final id = await s.startBatch('abs', DateTime(2026, 11, 28));
      await s.put(
        Edition(
          workId: 7,
          type: EditionType.audio,
          sourceId: 'abs',
          remoteId: 'li-1',
          batchId: id,
        ),
      );
      expect((await s.byRemote('abs', 'li-1'))!.workId, 7);
      expect(await s.byRemote('abs', 'nope'), isNull);
      expect(await s.workIdsWith(EditionType.audio), {7});
      expect(await s.inBatch(id), hasLength(1));
      await s.put(
        (await s.byRemote(
          'abs',
          'li-1',
        ))!.copyWith(state: EditionState.missing),
      );
      expect((await s.forSource('abs')).single.state, EditionState.missing);
      await s.finishBatch(
        id,
        now: DateTime(2026, 11, 28, 1),
        created: 1,
        linked: 0,
      );
      expect((await s.lastBatch('abs'))!.created, 1);
      await s.markUndone(id);
      expect(await s.lastBatch('abs'), isNull);
      await s.remove('abs', 'li-1');
      expect(await s.editionsOf(7), isEmpty);
    });
  });
}
