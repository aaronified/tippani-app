// What a sync takes from the server about a book's ratings and files (Tippani ADR-0954; the app's ADR-0075): the
// reader's own ratings of the book and of the audiobook, the ones Grimmory and Audiobookshelf hold where the reader has
// none, and the types of the files. Against the fake server speaking that contract and the real SQLite store. A server
// that does not know ratings leaves the phone's own alone.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_rating.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/pull_sync.dart';

import '../support/fake_server.dart';

Map<String, Object?> _book({Map<String, Object?>? extra}) => {
  'title': 'Meditations',
  'author': 'Marcus Aurelius',
  'published_year': 180,
  'status': '',
  'progress': 0,
  'genres': <String>[],
  ...?extra,
};

Map<String, Object?> _ratings({
  Object? book,
  Object? audio,
  Map<String, Object?>? bookIn,
  Map<String, Object?>? audioIn,
}) => {
  'book': {'own': book, 'inherited': bookIn},
  'audio': {'own': audio, 'inherited': audioIn},
};

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late FakeServer server;
  late SqliteLibraryStore lib;
  late AppController controller;
  late AppLog log;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer();
    final settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    log = AppLog();
    controller = AppController(
      settings,
      clientFactory: server.factory,
      log: log,
    );
    await controller.load();
    await controller.pair('ABCD2345', 'My Android phone');
    await controller.refresh();
    lib = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
    addTearDown(lib.close);
  });

  Future<Work> pulled({bool Function(int serverId)? waiting}) async {
    await PullSync(lib, controller, log: log, ratingWaiting: waiting).sync();
    return (await lib.works()).single;
  }

  test(
    'a sync takes both own ratings, the inherited ones and the files',
    () async {
      server.seed(
        '/books',
        _book(
          extra: {
            'ratings': _ratings(
              book: 7,
              bookIn: {'value': 8, 'source': 'grimmory'},
              audioIn: {'value': 6, 'source': 'audiobookshelf'},
            ),
            'formats': [
              {'format': 'EPUB', 'extension': 'epub', 'source': 'grimmory'},
              {'format': 'AUDIOBOOK', 'extension': 'm4b', 'source': 'grimmory'},
            ],
          },
        ),
      );
      final w = await pulled();
      expect(w.details.rating, 7);
      expect(w.details.audioRating, 0);
      expect(w.details.bookInherited, const InheritedRating(8, 'grimmory'));
      expect(
        w.details.audioInherited,
        const InheritedRating(6, 'audiobookshelf'),
      );
      expect(w.details.formats!.map((f) => f.name), ['EPUB', 'AUDIOBOOK']);
      // the own one shows, and the audiobook shows the inherited one
      expect(w.details.bookRating!.own, isTrue);
      expect(w.details.audioShown!.own, isFalse);
      expect(w.details.audioShown!.halves, 6);
    },
  );

  test('a rating changed on the server comes down at the next sync', () async {
    final id = server.seed(
      '/books',
      _book(extra: {'ratings': _ratings(book: 4)}),
    );
    expect((await pulled()).details.rating, 4);
    server.created['/books']!.firstWhere((r) => r['id'] == id)['ratings'] =
        _ratings(book: 9, audio: 5);
    final w = await pulled();
    expect(w.details.rating, 9);
    expect(w.details.audioRating, 5);
  });

  test(
    'a rating the reader took off on the server is gone from the phone',
    () async {
      final id = server.seed(
        '/books',
        _book(extra: {'ratings': _ratings(book: 4)}),
      );
      await pulled();
      server.created['/books']!.firstWhere((r) => r['id'] == id)['ratings'] =
          _ratings(book: null);
      expect((await pulled()).details.rating, 0);
    },
  );

  test(
    'a change of the reader\'s that waits to be sent is not undone',
    () async {
      final id = server.seed(
        '/books',
        _book(extra: {'ratings': _ratings(book: 4)}),
      );
      final first = await pulled();
      expect(first.details.rating, 4);
      // the reader rates it 5 stars on the phone with no server: it waits
      await lib.setWorkRating(first.id, 10);
      server.created['/books']!.firstWhere((r) => r['id'] == id)['ratings'] =
          _ratings(book: 4, bookIn: {'value': 6, 'source': 'grimmory'});
      final w = await pulled(waiting: (sid) => sid == id);
      expect(w.details.rating, 10, reason: 'the waiting change stays');
      expect(
        w.details.bookInherited,
        const InheritedRating(6, 'grimmory'),
        reason: 'what is inherited is still taken',
      );
      // sent: the server's own value is the phone's again
      server.created['/books']!.firstWhere((r) => r['id'] == id)['ratings'] =
          _ratings(book: 10);
      expect((await pulled()).details.rating, 10);
    },
  );

  test(
    'a server that does not know ratings leaves the phone\'s own alone',
    () async {
      server.seed('/books', _book());
      final first = await pulled();
      await lib.setWorkRating(first.id, 9);
      await lib.setWorkAudioRating(first.id, 3);
      final w = await pulled();
      expect(w.details.rating, 9);
      expect(w.details.audioRating, 3);
      expect(w.details.formats, isNull, reason: 'the server did not say');
      expect(w.details.bookInherited, isNull);
    },
  );

  test('files the server says there are none of are kept as none', () async {
    server.seed('/books', _book(extra: {'formats': const <Object?>[]}));
    final w = await pulled();
    expect(w.details.formats, isEmpty);
    expect(w.details.formats, isNotNull);
  });

  test(
    'files are not forgotten when a later answer says nothing of them',
    () async {
      final id = server.seed(
        '/books',
        _book(
          extra: {
            'formats': [
              {'format': 'PDF'},
            ],
          },
        ),
      );
      await pulled();
      server.created['/books']!
          .firstWhere((r) => r['id'] == id)
          .remove('formats');
      final w = await pulled();
      expect(w.details.formats!.single.name, 'PDF');
    },
  );

  test(
    'the own rating is not cleared by an answer with no ratings in it',
    () async {
      server.seed('/books', _book(extra: {'ratings': _ratings(book: 8)}));
      final first = await pulled();
      expect(first.details.rating, 8);
      server.created['/books']!.single.remove('ratings');
      expect((await pulled()).details.rating, 8);
    },
  );
}
