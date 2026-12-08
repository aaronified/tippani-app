// The library at the size a reader's grows to: ten thousand works, fifty thousand quotes, on real SQLite. Knows the
// store's own calls (the screens' side is in library_scale_screens_test.dart): every list is whole unless a page is
// asked for, the counts are the whole counts, a typo is corrected quickly, a bulk write is one notice, and the log
// mode keeps a backup and a restore whole.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/search/search_service.dart';

/// Ordinary words, so the library's vocabulary is the size a real one is (a few thousand words), not a dictionary of
/// random strings.
const _words = [
  'light',
  'shadow',
  'river',
  'mountain',
  'silence',
  'memory',
  'garden',
  'window',
  'morning',
  'evening',
  'stranger',
  'harbour',
  'lantern',
  'kingdom',
  'journey',
  'promise',
  'whisper',
  'thunder',
  'meadow',
  'winter',
  'summer',
  'library',
  'letter',
  'mirror',
  'forest',
  'candle',
  'ocean',
  'island',
  'village',
  'station',
  'courage',
  'patience',
  'sorrow',
  'wonder',
  'freedom',
  'reason',
  'season',
  'wisdom',
  'kindness',
  'quarrel',
  'between',
  'without',
  'because',
  'although',
  'beneath',
  'beyond',
  'always',
  'never',
  'little',
  'enough',
];

Map<String, Object?> _library(int works, int quotes) {
  final rnd = Random(7);
  String some(int n) => [
    for (var i = 0; i < n; i++)
      // a word, sometimes with a number after it: a few thousand distinct words in all
      rnd.nextInt(4) == 0
          ? '${_words[rnd.nextInt(_words.length)]}${rnd.nextInt(60)}'
          : _words[rnd.nextInt(_words.length)],
  ].join(' ');
  return {
    'version': SqliteLibraryStore.schemaVersion,
    'works': [
      for (var i = 1; i <= works; i++)
        {
          'id': i,
          'kind': i % 5 == 0 ? 'film' : 'book',
          'title': '${some(3)} $i',
          'creator': 'Author ${i % 900}',
          'created_at': DateTime.utc(2020).toIso8601String(),
          'updated_at': DateTime.utc(2020).toIso8601String(),
        },
    ],
    'quotes': [
      for (var i = 1; i <= quotes; i++)
        {
          'id': i,
          'work_id': i % 10 == 0 ? null : 1 + rnd.nextInt(works),
          'text': some(25),
          'noted_at': DateTime.utc(2020)
              .add(Duration(minutes: i))
              .toIso8601String(),
          'favorite': i % 50 == 0,
          'tags': i % 3 == 0 ? ['tag${i % 40}'] : const [],
        },
    ],
  };
}

Future<SqliteLibraryStore> _fresh() =>
    SqliteLibraryStore.open(inMemoryDatabasePath, singleInstance: false);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('no list is cut short', () {
    test('every quote comes back when no page is asked for, and the count is the whole count', () async {
      final store = await _fresh();
      await store.bulk(() async {
        for (var i = 0; i < 250; i++) {
          await store.addQuote(
            QuoteDraft(
              text: 'line $i',
              notedAt: DateTime.utc(2020).add(Duration(days: i)),
            ),
          );
        }
      });
      expect((await store.quotes()).length, 250);
      expect((await store.quotes(standalone: true)).length, 250);
      expect(await store.countQuotes(), 250);
      expect(await store.countQuotes(query: 'line'), 250);
      // a page is a page, and the last one holds what is left
      expect((await store.quotes(limit: 60, offset: 240)).length, 10);
      expect((await store.quotes(limit: 60)).first.text, 'line 249');
      await store.close();
    });

    test(
      'a quote is found by the server id it is linked to, however old',
      () async {
        final store = await _fresh();
        final old = await store.addQuote(
          QuoteDraft(text: 'the oldest', notedAt: DateTime.utc(1999)),
        );
        await store.setQuoteServerId(old.id, 42);
        await store.bulk(() async {
          for (var i = 0; i < 300; i++) {
            await store.addQuote(QuoteDraft(text: 'newer $i'));
          }
        });
        expect((await store.quotesByServerId(42)).single.text, 'the oldest');
        await store.close();
      },
    );

    test('Home counts by kind, finds the day in earlier years and favourites without reading every quote', () async {
      final store = await _fresh();
      final book = await store.addWork(const WorkDraft(title: 'Walden'));
      final film = await store.addWork(
        const WorkDraft(title: 'Casablanca', kind: WorkKind.film),
      );
      await store.addQuote(
        QuoteDraft(
          text: 'a',
          workId: book.id,
          notedAt: DateTime(2019, 3, 4, 12),
        ),
      );
      await store.addQuote(
        QuoteDraft(
          text: 'b',
          workId: film.id,
          favorite: true,
          notedAt: DateTime(2021, 3, 4, 12),
        ),
      );
      await store.addQuote(
        QuoteDraft(text: 'this year', notedAt: DateTime(2026, 3, 4, 9)),
      );
      await store.addQuote(
        QuoteDraft(text: 'other day', notedAt: DateTime(2020, 3, 5, 9)),
      );
      final kinds = await store.kindCounts();
      expect(kinds[WorkKind.book], (works: 1, quotes: 1));
      expect(kinds[WorkKind.film], (works: 1, quotes: 1));
      final day = DateTime(2026, 3, 4, 18);
      expect(
        [for (final q in await store.quotes(onThisDay: day)) q.text],
        ['b', 'a'],
      );
      expect(await store.countQuotes(onThisDay: day), 2);
      expect(await store.countQuotes(favouritesOnly: true), 1);
      await store.close();
    });

    test('the speakers and the tag counts are read by the store', () async {
      final store = await _fresh();
      await store.addQuote(
        QuoteDraft(text: 'x', speaker: 'Rick', notedAt: DateTime.utc(2020)),
      );
      await store.addQuote(
        QuoteDraft(
          text: 'y',
          speaker: 'Ilsa',
          tags: const ['love'],
          notedAt: DateTime.utc(2021),
        ),
      );
      await store.addQuote(
        QuoteDraft(text: 'z', speaker: 'Rick', tags: const ['love', 'war']),
      );
      expect(await store.speakers(), ['Rick', 'Ilsa']);
      expect(await store.tagCounts(), {'love': 2, 'war': 1});
      await store.close();
    });
  });

  group('a bulk write', () {
    test('is one write and one notice: no change per row, and nothing the automatic sync counts', () async {
      final store = await _fresh();
      var changes = 0, updates = 0;
      store.changes.listen((_) => changes++);
      store.updates.listen((_) => updates++);
      await store.bulk(() async {
        for (var i = 0; i < 500; i++) {
          await store.addWork(WorkDraft(title: 'Book $i'));
        }
      });
      expect(changes, 0);
      expect(updates, 1);
      expect((await store.works()).length, 500);
      await store.close();
    });

    test('the reader\'s own changes made at once are one change', () async {
      final store = await _fresh();
      var changes = 0, updates = 0;
      store.changes.listen((_) => changes++);
      store.updates.listen((_) => updates++);
      await store.bulk(() async {
        for (var i = 0; i < 20; i++) {
          await store.addQuote(QuoteDraft(text: 'q $i'));
        }
      }, edit: true);
      expect((changes, updates), (1, 1));
      await store.close();
    });

    test('that fails leaves nothing written and tells no one', () async {
      final store = await _fresh();
      await store.addWork(const WorkDraft(title: 'Kept'));
      var updates = 0;
      store.updates.listen((_) => updates++);
      await expectLater(
        store.bulk(() async {
          await store.addWork(const WorkDraft(title: 'Gone'));
          throw StateError('the network dropped');
        }),
        throwsStateError,
      );
      expect([for (final w in await store.works()) w.title], ['Kept']);
      expect(updates, 0);
      await store.close();
    });

    test('a cover is not the reader\'s edit: the screens hear of it, the sync does not', () async {
      final store = await _fresh();
      final w = await store.addWork(const WorkDraft(title: 'Walden'));
      var changes = 0, updates = 0;
      store.changes.listen((_) => changes++);
      store.updates.listen((_) => updates++);
      await store.setWorkCover(w.id, 'walden.jpg');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect((changes, updates), (0, 1));
      expect((await store.works()).single.cover, 'walden.jpg');
      await store.close();
    });
  });

  test('a work written is seen at once by the shared shelf', () async {
    final store = await _fresh();
    final w = await store.addWork(const WorkDraft(title: 'Walden'));
    expect((await store.worksIndex()).byId[w.id]!.title, 'Walden');
    await store.updateWork(w.id, const WorkDraft(title: 'Walden Two'));
    expect((await store.worksIndex()).byId[w.id]!.title, 'Walden Two');
    await store.setWorkCover(w.id, 'c.jpg');
    expect((await store.works()).single.cover, 'c.jpg');
    await store.close();
  });

  group('the log mode', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('tippani-wal'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('a library on disk writes ahead to a log, and a backup restored into another comes back whole with the log folded in', () async {
      final a = await SqliteLibraryStore.open('${dir.path}/a.db');
      final mode = await a.journalMode();
      expect(mode, 'wal');
      await a.bulk(() async {
        final w = await a.addWork(const WorkDraft(title: 'Walden'));
        for (var i = 0; i < 300; i++) {
          await a.addQuote(
            QuoteDraft(text: 'woods $i', workId: w.id, tags: const ['nature']),
          );
        }
      });
      // after a bulk write the log is folded into the file: a copy of the file alone is the whole library
      expect(File('${dir.path}/a.db-wal').lengthSync(), 0);
      final backup = await a.exportAll();
      final b = await SqliteLibraryStore.open('${dir.path}/b.db');
      await b.replaceAll(backup);
      expect(File('${dir.path}/b.db-wal').lengthSync(), 0);
      await a.close();
      await b.close();
      // the restored library opened again from its file alone
      final log = File('${dir.path}/b.db-wal');
      if (log.existsSync()) log.deleteSync();
      final again = await SqliteLibraryStore.open('${dir.path}/b.db');
      expect((await again.quotes()).length, 300);
      expect(await again.tagCounts(), {'nature': 300});
      await again.close();
    });
  });

  group('ten thousand works, fifty thousand quotes', () {
    late SqliteLibraryStore store;
    setUpAll(() async {
      store = await _fresh();
      await store.replaceAll(_library(10000, 50000));
    });
    tearDownAll(() => store.close());

    test('a search that finds nothing is corrected quickly, from the library\'s own words', () async {
      // warm: the first query of a test pays for the database's own start
      await store.countQuotes();
      final sw = Stopwatch()..start();
      final fixed = await LocalSearch(store).correctedWords('lantren wisdon');
      sw.stop();
      // ignore: avoid_print
      print('corrected in ${sw.elapsedMilliseconds} ms');
      expect(fixed, 'lantern wisdom');
      // generous: it takes tens of milliseconds; reading every quote and splitting it took seconds
      expect(sw.elapsedMilliseconds, lessThan(1000));
      // a word that is there is left alone, and nothing is offered
      expect(await LocalSearch(store).correctedWords('lantern'), isNull);
    });

    test('every one is counted and listed, the oldest included', () async {
      expect(await store.countQuotes(), 50000);
      final standalone = await store.countQuotes(standalone: true);
      expect(standalone, 5000);
      final oldest = await store.quotes(
        standalone: true,
        limit: 1,
        offset: standalone - 1,
      );
      expect(oldest.single.id, 10);
      expect((await store.works()).length, 10000);
    });
  });
}
