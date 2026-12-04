import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_moves.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/listen/portion/quote_audio_waiting.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_abs.dart';
import '../support/fake_checks.dart';
import '../support/fake_listen.dart';

/// What sending a portion leaves behind (ADR-0057): the audio time waiting for the approved quote, and an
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
  late FakeImports imports;
  late FakeAbs server;
  late AbsAccount abs;
  late ListenController player;
  late BookmarkPipeline pipeline;
  late BookmarkMoveQueue queue;
  late QuoteAudioWaiting waiting;
  late SettingsStore settings;
  var signedIn = true;

  Future<void> build() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    queue = BookmarkMoveQueue(settings);
    waiting = QuoteAudioWaiting(settings);
    backend = FakeListenBackend();
    imports = FakeImports();
    server = FakeAbs();
    abs = AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: server.client,
    );
    if (signedIn) {
      await abs.signInWithPassword('https://abs.example', 'test', '1234');
    }
    player = ListenController(backend);
    pipeline = BookmarkPipeline(
      player: player,
      imports: imports,
      absClient: abs.client,
      waiting: waiting,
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
      (await pipeline.sendPortion(
        clip(synced: synced),
        const Portion(4100, 4145),
        chapters: chapters,
      )).bookmark;

  int at(String call) => server.calls.indexWhere((c) => c.startsWith(call));

  group('the audio time of a sent quote', () {
    test(
      'is kept for the approved quote, with the portion and its chapter',
      () async {
        await send();
        final w = waiting.load().single;
        expect(w.title, 'Sapiens');
        expect(w.audio.start, 4100);
        expect(w.audio.end, 4145);
        expect(w.audio.itemId, 'li-1');
        expect(w.audio.chapter!.title, 'The Tree of Knowledge');
      },
    );

    test('is kept whatever the server can do (an older server only holds it on the phone)', () async {
      // the pipeline has no capabilities function here: nothing about the server decides what the phone keeps
      await send();
      expect(waiting.load(), hasLength(1));
    });

    test(
      'a clip with no portion screen is kept at where it was pressed',
      () async {
        backend.bookmarkList = [
          {
            ...row(),
            'clipStartSeconds': null,
            'clipSeconds': null,
            'sentences': null,
          },
        ];
        await player.refreshBookmarks();
        expect(await pipeline.sendTranscribed(), 1);
        final w = waiting.load().single;
        expect(w.audio.start, 4142.4);
        expect(w.audio.itemId, 'li-1');
      },
    );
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
      await abs.signInWithPassword('https://abs.example', 'test', '1234');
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

    test('the next pipeline run retries before it sends anything', () async {
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      server.failBookmarkCreate = true;
      await send();
      server.failBookmarkCreate = false;
      await pipeline.sendTranscribed();
      expect(server.bookmarks.keys, [4100]);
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
