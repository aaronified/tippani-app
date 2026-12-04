import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/listen/abs/abs_client.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';

void main() {
  late FakeAbs abs;

  setUp(() => abs = FakeAbs());

  // the client the app hands out: Audiobookshelf reached through a Tippani server
  Future<AbsClient> signedIn() async =>
      (await connectedAbs(abs)).account.client()!;

  group('library and book', () {
    test('lists books with the fields a card needs', () async {
      final c = await signedIn();
      final page = await c.books('lib-1');
      expect(page.total, 143);
      final b = page.books.single;
      expect(b.title, 'Sapiens');
      expect(b.author, 'Yuval Noah Harari');
      expect(b.narrator, 'Derek Perkins');
      expect(b.asin, 'B00ICN066A');
      expect(b.isbn, isEmpty, reason: 'a null ISBN becomes empty, not "null"');
      expect(b.numChapters, 2);
    });

    test('a book has chapters and tracks', () async {
      final c = await signedIn();
      final d = await c.book('li-1');
      expect(d.chapters.map((x) => x.title), ['One', 'Two']);
      expect(d.chapters.last.start, 600.5);
      expect(d.tracks.single.mimeType, 'audio/mp4');
    });

    test('me carries progress and bookmarks', () async {
      final c = await signedIn();
      final me = await c.me();
      expect(me.progress.single.currentTime, 30.5);
      expect(me.bookmarks, isEmpty);
    });
  });

  group('browsing', () {
    test('what the user is partway through', () async {
      final c = await signedIn();
      final list = await c.inProgress();
      expect(list.single.title, 'Sapiens');
    });

    test('series carry their books', () async {
      final c = await signedIn();
      final s = (await c.series('lib-1')).single;
      expect(s.name, 'Sapiens cycle');
      expect(s.books.single.id, 'li-1');
    });

    test(
      'a search finds titles and series, and nothing for nonsense',
      () async {
        final c = await signedIn();
        final hit = await c.search('lib-1', 'sapi');
        expect(hit.books.single.author, 'Yuval Noah Harari');
        expect(hit.series.single.name, 'Sapiens cycle');
        expect((await c.search('lib-1', 'zzz')).isEmpty, isTrue);
      },
    );

    test('a book carries how far the user is in it', () async {
      final c = await signedIn();
      final d = await c.book('li-1');
      expect(d.progress!.currentTime, 30.5);
    });

    test('a cover address needs no credential', () async {
      final u = (await signedIn()).coverUri('li-1', width: 300, stamp: 7);
      expect(u.path, '/api/items/li-1/cover');
      expect(u.queryParameters['width'], '300');
      expect(u.queryParameters['ts'], '7');
    });
  });

  group('playing', () {
    test('opens a session, syncs it and closes it', () async {
      final c = await signedIn();
      final s = await c.openPlaySession('li-1', deviceId: 'dev');
      expect(s.startTime, 30.5);
      expect(s.tracks.single.contentUrl, '/api/items/li-1/file/1');
      await c.syncSession(
        s.id,
        currentTime: 60,
        listened: 30,
        duration: s.duration,
      );
      await c.closeSession(s.id, currentTime: 61, listened: 1);
      expect(abs.sessions[s.id]!['open'], isFalse);
    });

    test('a session that is gone is notFound', () async {
      final c = await signedIn();
      await expectLater(
        c.syncSession('nope', currentTime: 1, listened: 1, duration: 10),
        throwsA(
          isA<AbsException>().having(
            (e) => e.failure,
            'failure',
            AbsFailure.notFound,
          ),
        ),
      );
    });

    test('an offline session is uploaded', () async {
      final c = await signedIn();
      await c.uploadLocalSession({'id': 'x', 'libraryItemId': 'li-1'});
      expect(abs.calls, contains('POST /api/session/local'));
    });
  });

  group('bookmarks', () {
    test('create, list and delete by time', () async {
      final c = await signedIn();
      final b = await c.createBookmark('li-1', time: 30, title: 'here');
      expect(b.time, 30);
      expect((await c.me()).bookmarks.single.title, 'here');
      await c.deleteBookmark('li-1', 30);
      expect((await c.me()).bookmarks, isEmpty);
    });

    test(
      'two bookmarks in the same second are one: ABS keys by time',
      () async {
        final c = await signedIn();
        await c.createBookmark('li-1', time: 30, title: 'first');
        await c.createBookmark('li-1', time: 30, title: 'second');
        final marks = (await c.me()).bookmarks;
        expect(marks, hasLength(1));
        expect(marks.single.title, 'second');
      },
    );
  });
}
