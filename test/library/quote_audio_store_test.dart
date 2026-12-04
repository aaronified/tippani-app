import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/bulk_ops.dart' show QuoteAsDraft;
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/portion/quote_audio.dart';

/// Where in the audiobook a quote was said, kept by the phone's own library (ADR-0057), against real SQLite.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const audio = QuoteAudio(
    start: 4100.5,
    end: 4145,
    itemId: 'li-1',
    chapter: AudioChapterRef(1, 'The Tree of Knowledge'),
    endChapter: AudioChapterRef(2, 'Next'),
  );

  late SqliteLibraryStore store;

  setUp(() async {
    store = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
  });
  tearDown(() => store.close());

  Future<Work> book() =>
      store.addWork(const WorkDraft(title: 'Sapiens', creator: 'Harari'));

  group('the store keeps the audio fields', () {
    test(
      'a quote with audio reads back whole, one without reads null',
      () async {
        final w = await book();
        final a = await store.addQuote(
          QuoteDraft(text: 'With.', workId: w.id, audio: audio),
        );
        final b = await store.addQuote(
          QuoteDraft(text: 'Without.', workId: w.id),
        );
        expect((await store.quote(a.id))!.audio, audio);
        expect((await store.quote(b.id))!.audio, isNull);
      },
    );

    test('a start with nothing else is kept as it is', () async {
      final w = await book();
      final q = await store.addQuote(
        QuoteDraft(
          text: 'Bare.',
          workId: w.id,
          audio: const QuoteAudio(start: 12),
        ),
      );
      final back = (await store.quote(q.id))!.audio!;
      expect(back.start, 12);
      expect(back.end, isNull);
      expect(back.itemId, '');
      expect(back.chapter, isNull);
    });

    test('a screen that does not know about audio saves the quote and the audio stays', () async {
      final w = await book();
      final q = await store.addQuote(
        QuoteDraft(text: 'Keep me.', workId: w.id, audio: audio),
      );
      // what the quote form and a bulk edit send: a draft with no audio
      await store.updateQuote(
        q.id,
        QuoteDraft(text: 'Keep me, edited.', workId: w.id, note: 'a note'),
      );
      expect((await store.quote(q.id))!.audio, audio);
      await store.updateQuote(q.id, q.toDraft(color: 'blue'));
      expect((await store.quote(q.id))!.audio, audio);
      await store.setFavorite(q.id, true);
      expect((await store.quote(q.id))!.audio, audio);
    });

    test('setQuoteAudio changes nothing else and is not an edit', () async {
      final w = await book();
      final q = await store.addQuote(QuoteDraft(text: 'Later.', workId: w.id));
      await store.markQuoteSynced(q.id, 'abc');
      var told = 0;
      final sub = store.changes.listen((_) => told++);
      addTearDown(sub.cancel);
      await store.setQuoteAudio(q.id, audio);
      final back = (await store.quote(q.id))!;
      expect(back.audio, audio);
      expect(back.syncedHash, 'abc');
      expect(back.updatedAt, q.updatedAt);
      expect(
        told,
        0,
        reason: 'the sync calls this; an announcement would start another run',
      );
    });

    test('a deleted quote that is put back has its audio', () async {
      final w = await book();
      final q = await store.addQuote(
        QuoteDraft(text: 'Undo.', workId: w.id, audio: audio),
      );
      await store.deleteQuote(q.id);
      await store.undeleteQuote(q);
      final back = (await store.quotes()).single;
      expect(back.audio, audio);
    });
  });

  group('backup and restore', () {
    test(
      'the audio fields go into a backup and come out of a restore',
      () async {
        final w = await book();
        await store.addQuote(
          QuoteDraft(text: 'With.', workId: w.id, audio: audio),
        );
        await store.addQuote(QuoteDraft(text: 'Without.', workId: w.id));
        final data = await store.exportAll();

        final other = await SqliteLibraryStore.open(
          inMemoryDatabasePath,
          singleInstance: false,
        );
        addTearDown(other.close);
        await other.replaceAll(data);
        final byText = {for (final q in await other.quotes()) q.text: q};
        expect(byText['With.']!.audio, audio);
        expect(byText['Without.']!.audio, isNull);
      },
    );

    test('a backup made before audio existed restores with no audio, and a damaged one is ignored', () async {
      final w = await book();
      await store.addQuote(QuoteDraft(text: 'Old.', workId: w.id));
      final data = await store.exportAll();
      final quotes = (data['quotes']! as List).cast<Map<String, Object?>>();
      expect(quotes.single.containsKey('audio'), isFalse);
      quotes.single['audio'] = {'start': 'not a number'};
      await store.replaceAll(data);
      expect((await store.quotes()).single.audio, isNull);
    });
  });

  test('a library from before the audio column is upgraded and its quotes are left alone', () async {
    final dir = await Directory.systemTemp.createTemp('tippani_audio_up');
    addTearDown(
      () => dir.delete(recursive: true).catchError((Object _) => dir),
    );
    final path = '${dir.path}/lib.db';
    // the library as version 7 made it: no `audio` column on quotes
    final old = await openDatabase(
      path,
      version: 7,
      singleInstance: false,
      onCreate: (db, v) async {
        await db.execute(
          "CREATE TABLE works (id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, title TEXT NOT NULL, creator TEXT NOT NULL DEFAULT '', year INTEGER, language TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, updated_at TEXT NOT NULL, server_id INTEGER, synced_hash TEXT, cover TEXT NOT NULL DEFAULT '', details TEXT NOT NULL DEFAULT '')",
        );
        await db.execute(
          "CREATE TABLE boards (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE COLLATE NOCASE, color TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, server_id INTEGER, synced_hash TEXT, server_row TEXT NOT NULL DEFAULT '')",
        );
        await db.execute(
          "CREATE TABLE quotes (id INTEGER PRIMARY KEY AUTOINCREMENT, work_id INTEGER REFERENCES works(id) ON DELETE CASCADE, text TEXT NOT NULL, translation TEXT NOT NULL DEFAULT '', language TEXT NOT NULL DEFAULT '', speaker TEXT NOT NULL DEFAULT '', chapter TEXT NOT NULL DEFAULT '', location TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', color TEXT NOT NULL DEFAULT 'yellow', favorite INTEGER NOT NULL DEFAULT 0, noted_at TEXT NOT NULL, source TEXT NOT NULL DEFAULT 'manual', created_at TEXT NOT NULL, updated_at TEXT NOT NULL, server_id INTEGER, synced_hash TEXT, board_id INTEGER REFERENCES boards(id) ON DELETE SET NULL, board_synced INTEGER)",
        );
        await db.execute(
          'CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE COLLATE NOCASE)',
        );
        await db.execute(
          'CREATE TABLE quote_tags (quote_id INTEGER NOT NULL REFERENCES quotes(id) ON DELETE CASCADE, tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE, PRIMARY KEY (quote_id, tag_id))',
        );
        await db.execute(
          "CREATE TABLE deletions (id INTEGER PRIMARY KEY AUTOINCREMENT, route TEXT NOT NULL, server_id INTEGER NOT NULL, deleted_at TEXT NOT NULL)",
        );
        await db.insert('works', {
          'kind': 'book',
          'title': 'Old book',
          'created_at': '2026-01-01T00:00:00.000Z',
          'updated_at': '2026-01-01T00:00:00.000Z',
        });
        await db.insert('quotes', {
          'work_id': 1,
          'text': 'An old quote.',
          'chapter': 'Three',
          'location': 'p. 9',
          'noted_at': '2026-01-02T00:00:00.000Z',
          'created_at': '2026-01-02T00:00:00.000Z',
          'updated_at': '2026-01-02T00:00:00.000Z',
          'server_id': 40,
          'synced_hash': 'h1',
        });
      },
    );
    await old.close();

    final upgraded = await SqliteLibraryStore.open(path, singleInstance: false);
    addTearDown(upgraded.close);
    final q = (await upgraded.quotes()).single;
    expect(q.text, 'An old quote.');
    expect(q.chapter, 'Three');
    expect(q.location, 'p. 9');
    expect(q.serverId, 40);
    expect(q.syncedHash, 'h1');
    expect(q.audio, isNull);
    await upgraded.setQuoteAudio(q.id, audio);
    expect((await upgraded.quote(q.id))!.audio, audio);
  });
}
