// A rating the reader gives on the phone goes to the server as `PUT /books/{id}/ratings` (Tippani ADR-0954; the app's
// ADR-0075): at once when the server answers, kept and sent later when it does not, never blocking the screen. A server
// without the `ratings` feature is not written to at all.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_server.dart';

Work _book({int? serverId = 4, WorkKind kind = WorkKind.book}) => Work(
  id: 1,
  kind: kind,
  title: 'Meditations',
  creator: 'Marcus Aurelius',
  year: 180,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: serverId,
);

void main() {
  late FakeServer server;
  late AppController controller;
  late OfflineWrites writes;
  late PairedWorkEdit edit;

  Future<void> start({bool ratings = true}) async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer();
    if (ratings) server.features.add('ratings');
    final settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    controller = AppController(settings, clientFactory: server.factory);
    await controller.load();
    await controller.pair('ABCD2345', 'My phone');
    await controller.refresh();
    writes = OfflineWrites(controller, settings);
    edit = PairedWorkEdit(controller, writes: writes);
    server.seed('/books', {'title': 'Meditations'}, id: 4);
  }

  List<String> ratingRequests() => [
    for (final r in server.requests)
      if (r.url.path.endsWith('/ratings')) '${r.method} ${r.url.path}',
  ];

  test('a book rating is sent as the half stars the reader set', () async {
    await start();
    final sent = await edit.setRatings(_book(), book: 9);
    expect(sent, isTrue);
    expect(server.ratingWrites, [
      {'id': 4, 'book': 9},
    ]);
    expect(writes.pending.value, 0);
  });

  test(
    'the book and the audiobook go separately, each to its own side',
    () async {
      await start();
      await edit.setRatings(_book(), audio: 7);
      await edit.setRatings(_book(), book: 5);
      expect(server.ratingWrites, [
        {'id': 4, 'audio': 7},
        {'id': 4, 'book': 5},
      ]);
    },
  );

  test(
    'taking a rating off sends null, which the server reads as none',
    () async {
      await start();
      await edit.setRatings(_book(), book: 0, audio: 0);
      expect(server.ratingWrites.single, {
        'id': 4,
        'book': null,
        'audio': null,
      });
    },
  );

  test(
    'with no server the change waits, and goes when the server answers',
    () async {
      await start();
      server.unreachable = true;
      final sent = await edit.setRatings(_book(), book: 8);
      expect(sent, isTrue, reason: 'it is kept, not refused');
      expect(writes.pending.value, 1);
      expect(writes.hasPending('/books/4/ratings'), isTrue);
      expect(writes.hasPending('/books/5/ratings'), isFalse);
      expect(server.ratingWrites, isEmpty);
      server.unreachable = false;
      await writes.flush();
      expect(server.ratingWrites, [
        {'id': 4, 'book': 8},
      ]);
      expect(writes.pending.value, 0);
      expect(writes.hasPending('/books/4/ratings'), isFalse);
    },
  );

  test('a refusal reaches the reader in the server\'s own words', () async {
    await start();
    server.refuseRatings = 'Grimmory did not accept that rating.';
    await expectLater(
      edit.setRatings(_book(), book: 8),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          'Grimmory did not accept that rating.',
        ),
      ),
    );
    expect(
      writes.pending.value,
      0,
      reason: 'a refusal is not kept to try again',
    );
  });

  test('a server without ratings is not written to', () async {
    await start(ratings: false);
    final sent = await edit.setRatings(_book(), book: 8);
    expect(sent, isFalse);
    expect(ratingRequests(), isEmpty);
    expect(writes.pending.value, 0);
  });

  test('a work the server does not have yet is not written to', () async {
    await start();
    expect(await edit.setRatings(_book(serverId: null), book: 8), isFalse);
    expect(ratingRequests(), isEmpty);
  });

  test('a film is not written to: only books have the ratings route', () async {
    await start();
    expect(await edit.setRatings(_book(kind: WorkKind.film), book: 8), isFalse);
    expect(ratingRequests(), isEmpty);
  });

  test('nothing to change sends nothing', () async {
    await start();
    expect(await edit.setRatings(_book()), isTrue);
    expect(ratingRequests(), isEmpty);
  });

  test('without a queue it still sends at once', () async {
    await start();
    final plain = PairedWorkEdit(controller);
    expect(await plain.setRatings(_book(), book: 6), isTrue);
    expect(server.ratingWrites.single, {'id': 4, 'book': 6});
  });

  test(
    'the details of a work are read with the rating still waiting kept',
    () async {
      await start();
      server.created['/books']!.single['ratings'] = {
        'book': {'own': 2, 'inherited': null},
        'audio': {'own': null, 'inherited': null},
      };
      // a change of the reader's waits for the server
      server.unreachable = true;
      await edit.setRatings(_book(), book: 9);
      server.unreachable = false;
      final waiting = PairedWorkDetails(
        controller,
        ratingWaiting: (id) => writes.hasPending('/books/$id/ratings'),
      );
      final kept = await waiting.fetch(_book());
      expect(kept!.ratingsFromServer, isFalse);
      // once it is sent the server's own is taken again
      await writes.flush();
      final after = await waiting.fetch(_book());
      expect(after!.ratingsFromServer, isTrue);
      expect(after.rating, 9);
    },
  );

  test('saving a work does not send the ratings or files back', () async {
    await start();
    server.created['/books']!.single
      ..['ratings'] = {
        'book': {'own': 4, 'inherited': null},
        'audio': {'own': null, 'inherited': null},
      }
      ..['formats'] = [
        {'format': 'EPUB'},
      ];
    await edit.setFavorite(_book(), true);
    final put = server.requests.lastWhere(
      (r) => r.method == 'PUT' && r.url.path.endsWith('/books/4'),
    );
    final sent = jsonDecode(put.body) as Map;
    expect(sent['favorite'], isTrue);
    expect(sent.containsKey('ratings'), isFalse);
    expect(sent.containsKey('formats'), isFalse);
  });
}
