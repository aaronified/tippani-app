// What a sync takes from the server about a book's series (the app's ADR-0085). The owner, 10 December 2026: "I have the
// whole arsene lupin collection, but here I see only two marked as such. When i opened another one's details page, that
// got added there as well. I think the issue is the sync." The series and its place came with a book only when its page was
// opened; they now come with every sync, and the library stacks them without opening each. Against the fake server and the
// real SQLite store.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_stacks.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/pull_sync.dart';

import '../support/fake_server.dart';

Map<String, Object?> _book(
  String title, {
  String series = '',
  num index = 0,
  String isbn = '',
}) => {
  'title': title,
  'author': 'Maurice Leblanc',
  'published_year': 1907,
  'status': '',
  'progress': 0,
  'genres': <String>[],
  'series': series,
  'series_index': index,
  'isbn': isbn,
};

const _lupin = 'Arsène Lupin';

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

  Future<Map<String, Work>> pulled() async {
    await PullSync(lib, controller, log: log).sync();
    return {for (final w in await lib.works()) w.title: w};
  }

  /// The collection as a Grimmory that knows the series of five of the eight books has it.
  void lupin() {
    server
      ..seed(
        '/books',
        _book('Arsène Lupin, gentleman-cambrioleur', series: _lupin, index: 1),
      )
      ..seed(
        '/books',
        _book('Arsène Lupin contre Herlock Sholmès', series: _lupin, index: 2),
      )
      ..seed('/books', _book("L'Aiguille creuse", series: _lupin, index: 3))
      ..seed('/books', _book('813', series: _lupin, index: 4))
      ..seed('/books', _book('Le Bouchon de cristal', series: _lupin, index: 5))
      ..seed('/books', _book("Les Huit Coups de l'horloge"))
      ..seed('/books', _book('La Comtesse de Cagliostro'))
      ..seed('/books', _book("Le Triangle d'or"));
  }

  test('one sync gives every book its series and its place, without opening any page', () async {
    lupin();
    final got = await pulled();
    expect(got['813']!.details.series, '$_lupin #4');
    expect(got["L'Aiguille creuse"]!.details.series, '$_lupin #3');
    expect(
      got.values.where((w) => w.details.series.isNotEmpty).length,
      5,
      reason: 'the five books the server has a series for, and no other',
    );
    expect(got["Le Triangle d'or"]!.details.series, '');
    // a book that has only a series from the sync has no page details yet, so opening it still fetches them
    expect(got['813']!.details.hasNoRecord, isTrue);
  });

  test(
    'the books stack by series on the phone, in the order of their numbers',
    () async {
      lupin();
      final got = await pulled();
      final items = stackWorks(got.values.toList(), series: true);
      final stacks = items.whereType<WorkStack>().toList();
      expect(stacks, hasLength(1));
      expect(stacks.single.name, _lupin);
      expect(stacks.single.works.map((w) => w.title), [
        'Arsène Lupin, gentleman-cambrioleur',
        'Arsène Lupin contre Herlock Sholmès',
        "L'Aiguille creuse",
        '813',
        'Le Bouchon de cristal',
      ]);
      expect(items.whereType<SingleWork>(), hasLength(3));
    },
  );

  test(
    'a series the server learns later joins the stack at the next sync',
    () async {
      lupin();
      await pulled();
      final row = server.created['/books']!.firstWhere(
        (r) => r['title'] == "Les Huit Coups de l'horloge",
      );
      row['series'] = _lupin;
      row['series_index'] = 6;
      final got = await pulled();
      expect(got["Les Huit Coups de l'horloge"]!.details.series, '$_lupin #6');
      final stack = stackWorks(
        got.values.toList(),
        series: true,
      ).whereType<WorkStack>().single;
      expect(stack.works.last.title, "Les Huit Coups de l'horloge");
    },
  );

  test('a row with no series does not blank the one the phone holds, and a second sync changes nothing', () async {
    lupin();
    await pulled();
    final row = server.created['/books']!.firstWhere(
      (r) => r['title'] == '813',
    );
    row['series'] = '';
    row['series_index'] = 0;
    final got = await pulled();
    expect(got['813']!.details.series, '$_lupin #4');
    final again = await pulled();
    expect(again['813']!.details.series, '$_lupin #4');
    expect(again['813']!.updatedAt, got['813']!.updatedAt);
  });

  test('a series the server renames comes down, and a number already in the name is not added twice', () async {
    server
      ..seed('/books', _book('Dune', series: 'Dune Chronicles', index: 1))
      ..seed(
        '/books',
        _book('Dune Messiah', series: 'Dune Chronicles #2', index: 2),
      )
      ..seed(
        '/books',
        _book('Children of Dune', series: 'Dune Chronicles', index: 3.5),
      );
    final got = await pulled();
    expect(got['Dune']!.details.series, 'Dune Chronicles #1');
    expect(got['Dune Messiah']!.details.series, 'Dune Chronicles #2');
    expect(got['Children of Dune']!.details.series, 'Dune Chronicles #3.5');
    server.created['/books']!.firstWhere(
      (r) => r['title'] == 'Dune',
    )['series'] = 'Dune Saga';
    expect((await pulled())['Dune']!.details.series, 'Dune Saga #1');
  });

  test('the ISBN fills a blank and never replaces one', () async {
    server.seed('/books', _book('Dune', isbn: '9780441013593'));
    final got = await pulled();
    expect(got['Dune']!.details.isbn, '9780441013593');
    server.created['/books']!.single['isbn'] = '9780000000000';
    expect((await pulled())['Dune']!.details.isbn, '9780441013593');
  });

  group('joinSeries', () {
    test('joins a name and a place', () {
      expect(joinSeries('Mythos', 3), 'Mythos #3');
      expect(joinSeries('Mythos', 3.0), 'Mythos #3');
      expect(joinSeries('Mythos', 2.5), 'Mythos #2.5');
      expect(joinSeries('  Mythos ', '4'), 'Mythos #4');
    });
    test(
      'leaves a name alone when it has no usable place or already has one',
      () {
        expect(joinSeries('Mythos', 0), 'Mythos');
        expect(joinSeries('Mythos', null), 'Mythos');
        expect(joinSeries('Mythos', -1), 'Mythos');
        expect(joinSeries('Mythos #3', 3), 'Mythos #3');
        expect(joinSeries('', 3), '');
      },
    );
  });

  test(
    'a library from before this change reads the whole feed once more',
    () async {
      final dir = await Directory.systemTemp.createTemp('series_sync_');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}${Platform.pathSeparator}lib.db';
      // a library as the previous version left it: a place kept in the change feed
      final first = await SqliteLibraryStore.open(path, singleInstance: false);
      await first.setSyncCursor('me', 'abc');
      expect(await first.syncCursor('me'), 'abc');
      await first.close();
      final old = await databaseFactory.openDatabase(path);
      await old.setVersion(12);
      await old.close();
      final upgraded = await SqliteLibraryStore.open(
        path,
        singleInstance: false,
      );
      addTearDown(upgraded.close);
      expect(await upgraded.syncCursor('me'), isNull);
    },
  );
}
