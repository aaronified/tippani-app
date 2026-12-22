import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/library/bulk_ops.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_moves.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';
import '../support/fake_listen.dart';

/// What adding a portion leaves behind (ADR-0112): the quote in the library with its audio time, and an
/// Audiobookshelf move that did not finish, retried quietly.
final chapters = bookChapters([
  (title: 'An Animal of No Significance', start: 0, end: 4094),
  (title: 'The Tree of Knowledge', start: 4094, end: 9000),
]);

Map<String, Object?> row({String uuid = 'u1', bool synced = true}) => {
  'uuid': uuid,
  'itemId': 'li-1',
  'bookTitle': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'language': 'English',
  'positionSeconds': 4142.4,
  'chapterTitle': 'Chapter 2',
  'createdAt': DateTime.utc(2026, 11, 28, 14, 5).millisecondsSinceEpoch,
  'state': 'transcribed',
  'transcript': 'whole clip words',
  'hasClip': true,
  'absSynced': synced,
  'clipStartSeconds': 4052.0,
  'clipSeconds': 120.0,
  'sentences': [
    {'text': 'Fiction has enabled us.', 'start': 48, 'end': 64},
    {'text': 'We can weave common myths.', 'start': 64, 'end': 80},
  ],
};

void main() {
  late FakeListenBackend backend;
  late MemoryLibrary library;
  late Work work;
  late FakeAbs server;
  late FakeTippani tippani;
  late AbsAccount abs;
  late ListenController player;
  late BookmarkPipeline pipeline;
  late BookmarkMoveQueue queue;
  late SettingsStore settings;
  var signedIn = true;

  Future<void> build() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    queue = BookmarkMoveQueue(settings);
    backend = FakeListenBackend();
    library = MemoryLibrary();
    work = await library.addWork(const WorkDraft(title: 'Sapiens'));
    server = FakeAbs();
    final connected = await connectedAbs(
      server,
      account: 'phone',
      connected: signedIn,
    );
    tippani = connected.server;
    abs = connected.account;
    player = ListenController(backend);
    pipeline = BookmarkPipeline(
      player: player,
      library: library,
      workIdOf: (itemId) async => itemId == 'li-1' ? work.id : null,
      absClient: abs.client,
      moves: queue,
    );
    backend.bookmarkList = [row()];
    await player.refreshBookmarks();
    backend.calls.clear();
    server.calls.clear();
  }

  setUp(() async {
    signedIn = true;
    await build();
  });

  BookmarkClip clip({bool synced = true}) =>
      BookmarkClip.fromMap(row(synced: synced))!;

  Future<BookmarkMove> send({bool synced = true}) async =>
      (await pipeline.addPortion(
        clip(synced: synced),
        const Portion(4100, 4145),
        chapters: chapters,
      )).bookmark;

  int at(String call) => server.calls.indexWhere((c) => c.startsWith(call));

  group('the quote an added clip becomes', () {
    test(
      'is on its work with the chosen words, the portion time and its chapter',
      () async {
        await send();
        final q = (await library.quotes(workId: work.id)).single;
        expect(q.text, 'Fiction has enabled us. We can weave common myths.');
        expect(q.tags, ['bookmark']);
        expect(q.audio!.start, 4100);
        expect(q.audio!.end, 4145);
        expect(q.audio!.itemId, 'li-1');
        expect(q.audio!.chapter!.title, 'The Tree of Knowledge');
        expect(q.chapter, 'The Tree of Knowledge');
        expect(q.location, '1:08:20\u20131:09:05 \u00b7 The Tree of Knowledge');
      },
    );

    test('a portion that crosses a chapter names the end chapter', () async {
      await pipeline.addPortion(
        clip(),
        const Portion(4060, 4140),
        chapters: chapters,
      );
      final q = (await library.quotes(workId: work.id)).single;
      expect(q.chapter, 'An Animal of No Significance');
      expect(q.location, contains('ends in The Tree of Knowledge'));
      expect(q.audio!.endChapter!.title, 'The Tree of Knowledge');
    });

    test('the clip is marked done on the phone', () async {
      await send();
      expect(backend.methods, contains('markQueued'));
    });

    test(
      'a book that is not in the library adds nothing and says so',
      () async {
        final b = BookmarkClip.fromMap({...row(), 'itemId': 'elsewhere'})!;
        await expectLater(
          pipeline.addPortion(b, const Portion(4100, 4145), chapters: chapters),
          throwsA(isA<NoWorkForBookmark>()),
        );
        expect(await library.quotes(), isEmpty);
        expect(backend.methods, isNot(contains('markQueued')));
      },
    );

    test(
      'a clip with no portion screen is added whole, at where it was pressed',
      () async {
        final old = BookmarkClip.fromMap({
          ...row(),
          'clipStartSeconds': null,
          'clipSeconds': null,
          'sentences': null,
        })!;
        await pipeline.addWhole(old);
        final q = (await library.quotes(workId: work.id)).single;
        expect(q.text, 'whole clip words');
        expect(q.audio!.start, 4142.4);
        expect(q.audio!.itemId, 'li-1');
      },
    );

    test(
      'tuning it again changes its words and time and keeps the reader\'s note',
      () async {
        await send();
        final q = (await library.quotes(workId: work.id)).single;
        await library.updateQuote(q.id, q.toDraft(note: 'mine'));
        final mine = (await library.quotes(workId: work.id)).single;
        await pipeline.updatePortion(
          clip(),
          mine,
          const Portion(4052, 4100),
          chapters: chapters,
        );
        final now = (await library.quotes(workId: work.id)).single;
        expect(now.id, q.id);
        expect(now.audio!.start, 4052);
        expect(now.note, 'mine');
        expect(now.text, isNot(q.text));
      },
    );

    test('is found again from its clip by the book and the time', () async {
      await send();
      final found = await pipeline.quoteOf(clip());
      expect(found, isNotNull);
      expect(
        await pipeline.quoteOf(
          BookmarkClip.fromMap({...row(), 'itemId': 'x'})!,
        ),
        isNull,
      );
    });
  });

  group('a move that did not finish', () {
    test(
      'a failed move is kept, the screen is told, and nothing was lost',
      () async {
        server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
        server.failBookmarkCreate = true;
        expect(await send(), BookmarkMove.failed);
        expect(queue.load().single.to, 4100);
        expect(server.bookmarks.keys, [4142]);
      },
    );

    test(
      'the retry makes the new bookmark first and deletes the old after',
      () async {
        server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
        server.failBookmarkCreate = true;
        await send();
        server.failBookmarkCreate = false;
        server.calls.clear();

        expect(await pipeline.retryMoves(), 1);
        expect(at('POST /api/me/item/li-1/bookmark'), isNonNegative);
        expect(
          at('POST /api/me/item/li-1/bookmark'),
          lessThan(at('DELETE /api/me/item/li-1/bookmark/4142')),
        );
        expect(server.bookmarks.keys, [4100]);
        expect(queue.load(), isEmpty);
        final set = backend.calls.where((c) => c.$1 == 'setPortion').last;
        expect(set.$2!['moved'], isTrue);
      },
    );

    test('a move whose new bookmark was made and whose delete failed only deletes again', () async {
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      server.failBookmarkDelete = true;
      expect(await send(), BookmarkMove.failed);
      expect(queue.load().single.created, isTrue);
      expect(server.bookmarks.keys.toSet(), {
        4100,
        4142,
      }, reason: 'two, never none');

      server.failBookmarkDelete = false;
      server.calls.clear();
      expect(await pipeline.retryMoves(), 1);
      expect(at('POST /api/me/item/li-1/bookmark'), -1);
      expect(server.bookmarks.keys, [4100]);
      expect(queue.load(), isEmpty);
    });

    test('while the retry still fails the move stays queued', () async {
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      server.failBookmarkCreate = true;
      await send();
      expect(await pipeline.retryMoves(), 0);
      expect(queue.load(), hasLength(1));
    });

    test('with no Audiobookshelf sign-in the move waits for one', () async {
      signedIn = false;
      await build();
      expect(await send(), BookmarkMove.noClient);
      expect(queue.load(), hasLength(1));
      expect(await pipeline.retryMoves(), 0);
      await connectAbsOnServer(tippani, abs);
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      expect(await pipeline.retryMoves(), 1);
      expect(server.bookmarks.keys, [4100]);
    });

    test(
      'a press still waiting to be sent is moved once it has been',
      () async {
        backend.bookmarkList = [row(synced: false)];
        await player.refreshBookmarks();
        expect(await send(synced: false), BookmarkMove.notSent);
        expect(queue.load(), hasLength(1));
        expect(await pipeline.retryMoves(), 0);
        expect(server.bookmarks, isEmpty);

        server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
        backend.bookmarkList = [row(synced: true)];
        expect(await pipeline.retryMoves(), 1);
        expect(server.bookmarks.keys, [4100]);
      },
    );

    test(
      'a bookmark that was deleted on the phone is dropped from the queue',
      () async {
        server.failBookmarkCreate = true;
        await send();
        backend.bookmarkList = [row(uuid: 'another')];
        await pipeline.retryMoves();
        expect(queue.load(), isEmpty);
      },
    );

    test('an empty answer from the native side drops nothing', () async {
      server.failBookmarkCreate = true;
      await send();
      backend.bookmarkList = <Object?>[];
      await pipeline.retryMoves();
      expect(queue.load(), hasLength(1));
    });

    test('no network: the retry is quiet and the entry stays', () async {
      server.failBookmarkCreate = true;
      await send();
      server.failBookmarkCreate = false;
      server.unreachable = true;
      expect(await pipeline.retryMoves(), 0);
      expect(queue.load(), hasLength(1));
    });

    test('a move that works the first time leaves nothing queued', () async {
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      expect(await send(), BookmarkMove.moved);
      expect(queue.load(), isEmpty);
    });

    test('a move nobody could finish is dropped after a month', () async {
      await queue.add(
        PendingMove(
          uuid: 'u1',
          itemId: 'li-1',
          from: 1,
          to: 2,
          end: 3,
          title: 't',
          at: DateTime.now().subtract(const Duration(days: 31)),
        ),
      );
      expect(queue.load(), isEmpty);
    });
  });

  test(
    'the audio kept for a sent quote round-trips through its stored text',
    () {
      const a = QuoteAudio(
        start: 1.5,
        end: 2,
        itemId: 'x',
        chapter: AudioChapterRef(0, 'One'),
      );
      expect(QuoteAudio.decode(QuoteAudio.encode(a)), a);
      expect(QuoteAudio.decode(''), isNull);
      expect(QuoteAudio.decode('{broken'), isNull);
    },
  );
}
