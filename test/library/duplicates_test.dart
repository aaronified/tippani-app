import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/bulk_ops.dart';
import 'package:tippani/library/duplicates.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/mirror/edition_store.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late SqliteLibraryStore store;
  setUp(() async {
    store = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
  });
  tearDown(() => store.close());

  Future<Work> add(
    String title, {
    String creator = '',
    WorkKind kind = WorkKind.book,
  }) => store.addWork(WorkDraft(title: title, creator: creator, kind: kind));

  group('finding duplicates', () {
    test('a series written after the title by one source is the same book as the bare title', () async {
      final bare = await add('Deadhouse Gates', creator: 'Steven Erikson');
      final tagged = await add(
        'Deadhouse Gates (The Malazan Book of the Fallen, #2)',
        creator: 'Steven Erikson',
      );
      final sub = await add(
        'Deadhouse Gates: Book Two of The Malazan Book of the Fallen',
        creator: 'Steven Erikson',
      );
      final groups = findDuplicates([bare, tagged, sub]);
      expect(groups, hasLength(1));
      expect(groups.single.works, hasLength(3));
    });

    test('a series name and number after a colon is a series tag', () async {
      final bare = await add('The Bonehunters', creator: 'Steven Erikson');
      final tagged = await add(
        'The Bonehunters: The Malazan Book of the Fallen 6',
        creator: 'Steven Erikson',
      );
      final groups = findDuplicates([bare, tagged]);
      expect(groups, hasLength(1));
      expect(groups.single.works, hasLength(2));
    });

    test(
      'two volumes that both name their number are different books',
      () async {
        final a = await add('Dune (Book 1)', creator: 'Frank Herbert');
        final b = await add('Dune (Book 2)', creator: 'Frank Herbert');
        expect(findDuplicates([a, b]), isEmpty);
      },
    );

    test(
      'a different book that shares the start of a title is not joined',
      () async {
        final a = await add('Foundation', creator: 'Isaac Asimov');
        final b = await add(
          'Foundation and Empire (Foundation #2)',
          creator: 'Isaac Asimov',
        );
        expect(findDuplicates([a, b]), isEmpty);
      },
    );

    test('a format or printing in brackets is not part of the title', () async {
      final a = await add('Gardens of the Moon', creator: 'Steven Erikson');
      final b = await add(
        'Gardens of the Moon (Unabridged)',
        creator: 'Steven Erikson',
      );
      final groups = findDuplicates([a, b]);
      expect(groups, hasLength(1));
      expect(
        groups.single.works.map((w) => w.id),
        unorderedEquals([a.id, b.id]),
      );
    });

    test('a volume number in brackets still tells two books apart', () async {
      final a = await add('Foo (Book 1)', creator: 'Ann Author');
      final b = await add('Foo (Book 2)', creator: 'Ann Author');
      expect(findDuplicates([a, b]), isEmpty);
    });

    test('the same title and first author, however it is written', () async {
      final a = await add('The Hobbit', creator: 'J. R. R. Tolkien');
      final b = await add('Hobbit', creator: 'Tolkien J. R. R.');
      await add('Dune', creator: 'Frank Herbert');
      final g = findDuplicates(await store.works());
      expect(g, hasLength(1));
      expect(g.single.works.map((w) => w.id).toSet(), {a.id, b.id});
    });

    test('a title one slip apart is found, with the same author', () async {
      await add('The Brothers Karamazov', creator: 'Dostoevsky');
      await add('The Brothers Karamasov', creator: 'Dostoevsky');
      await add('Brothers Karamasov', creator: 'Somebody Else');
      expect(findDuplicates(await store.works()), hasLength(1));
    });

    test('a short title must match exactly', () async {
      await add('Dune', creator: 'Frank Herbert');
      await add('Dunk', creator: 'Frank Herbert');
      expect(findDuplicates(await store.works()), isEmpty);
    });

    test('volumes that differ in a number are not a slip', () async {
      await add('Foundation 1', creator: 'Asimov');
      await add('Foundation 2', creator: 'Asimov');
      expect(findDuplicates(await store.works()), isEmpty);
    });

    test('a group the reader dismissed stays away until it grows', () async {
      await add('Walden', creator: 'Thoreau');
      await add('Walden', creator: 'Thoreau');
      final key = findDuplicates(await store.works()).single.key;
      expect(findDuplicates(await store.works(), dismissed: {key}), isEmpty);
      await add('Walden', creator: 'Thoreau');
      expect(
        findDuplicates(await store.works(), dismissed: {key}),
        hasLength(1),
      );
    });

    test('another author is another book', () async {
      await add('Walden', creator: 'Thoreau');
      await add('Walden', creator: 'Somebody Else');
      expect(findDuplicates(await store.works()), isEmpty);
    });

    test('a book with no author joins the one author its title has', () async {
      await add('Walden', creator: 'Thoreau');
      await add('Walden');
      expect(findDuplicates(await store.works()), hasLength(1));
    });

    test(
      'a book with no author is not guessed among several authors',
      () async {
        await add('Walden', creator: 'Thoreau');
        await add('Walden', creator: 'Somebody Else');
        await add('Walden');
        expect(findDuplicates(await store.works()), isEmpty);
      },
    );

    test('a book and a film of one title are not duplicates', () async {
      await add('Dune', creator: 'Frank Herbert');
      await add('Dune', kind: WorkKind.film);
      expect(findDuplicates(await store.works()), isEmpty);
    });

    test(
      'the most quoted is suggested, then the one with an edition',
      () async {
        final a = await add('Walden', creator: 'Thoreau');
        final b = await add('Walden', creator: 'Thoreau');
        final c = await add('Walden', creator: 'Thoreau');
        final eds = {
          c.id: [
            Edition(
              workId: c.id,
              type: EditionType.audio,
              sourceId: 'abs',
              remoteId: 'x',
            ),
          ],
        };
        var g = findDuplicates(await store.works(), editions: eds);
        expect(g.single.suggested.id, c.id);
        g = findDuplicates(
          await store.works(),
          editions: eds,
          quoteCounts: {b.id: 3},
        );
        expect(g.single.suggested.id, b.id);
        expect(g.single.others.map((w) => w.id), isNot(contains(b.id)));
        expect(a.id, isNot(b.id));
      },
    );
  });

  test('merging moves the audiobook edition and a missing cover', () async {
    final editions = MemoryEditionStore();
    final keep = await add('Walden', creator: 'Thoreau');
    final gone = await add('Walden', creator: 'Thoreau');
    await store.setWorkCover(gone.id, 'abs.png');
    await editions.put(
      Edition(
        workId: gone.id,
        type: EditionType.audio,
        sourceId: 'abs',
        remoteId: 'li-9',
      ),
    );
    final r = await BulkOps(
      store,
      editions: editions,
    ).mergeWorks(keep, [(await store.work(gone.id))!]);
    expect(r.changed, 1);
    expect(await store.work(gone.id), isNull);
    final e = (await editions.editionsOf(keep.id)).single;
    expect(e.remoteId, 'li-9');
    expect(e.matchedBy, 'user');
    expect((await store.work(keep.id))!.cover, 'abs.png');
  });
}
