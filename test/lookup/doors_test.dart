// The four doors to a lookup: the server is asked while it answers, this phone while there is none or it fails, and a
// server that says "nothing" has had its say (ADR-0156). It knows the doors' own calls and the fake suppliers'
// addresses, since which of two sides was asked is what is being held.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart' show ApiFailure;
import 'package:tippani/api/server_call.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/lookup/check.dart';
import 'package:tippani/lookup/doors.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/push_sync.dart';
import 'package:tippani/tools/cover_search.dart';
import 'package:tippani/tools/work_edit_service.dart';
import 'package:tippani/tools/work_lookup.dart';

import '../support/fake_metadata.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'fake_web.dart';

/// The phone's cover folder, in memory.
class Covers extends CoverSource implements LocalCovers {
  final kept = <String, Uint8List>{};

  @override
  Future<String> keepLocal(Uint8List bytes, String fileName) async {
    final name = 'kept${kept.length}.${fileName.split('.').last}';
    kept[name] = bytes;
    return name;
  }

  @override
  Future<int> widthOfKept(String name) async => 0;

  @override
  Future<Never?> fileFor(String name) async => null;

  @override
  Future<String?> upload(Work work, Uint8List bytes, String fileName) async =>
      null;
}

/// A server's lookup that answers, or fails, as told.
class ServerLookup implements WorkLookup {
  ServerLookup({this.paired = true, this.says = const [], this.fails});

  bool paired;
  List<WorkMatch> says;
  ServerException? fails;
  var asked = 0;

  @override
  bool get available => paired;

  @override
  Future<List<WorkMatch>> find(
    WorkKind kind,
    String title, {
    String creator = '',
  }) async {
    asked++;
    if (fails != null) throw fails!;
    return says;
  }
}

Future<AppController> controller(
  FakeServer server, {
  bool paired = true,
}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final c = AppController(
    SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    clientFactory: server.factory,
  );
  await c.load();
  if (paired) await c.pair('ABCD2345', 'My phone');
  return c;
}

FakeWeb books() => FakeWeb({
  'googleapis.com': json(googleVolumes),
  'openlibrary.org': json(openLibraryDocs),
});

PhoneLookups phone(FakeWeb web, [Map<String, String>? keys]) =>
    PhoneLookups(FakeKeys(keys), client: web.client);

void main() {
  group('who is asked', () {
    Future<(List<WorkMatch>, FallbackWorkLookup)> ask(
      ServerLookup server,
      FakeWeb web,
    ) async {
      final door = FallbackWorkLookup(server, phone(web));
      return (await door.find(WorkKind.book, 'Fooled by Randomness'), door);
    }

    test('a server that answers is the answer, "nothing" included', () async {
      final web = books();
      final (got, door) = await ask(ServerLookup(), web);
      expect(got, isEmpty);
      expect(door.foundByPhone, isFalse);
      expect(web.asked, isEmpty);
    });

    test('with no server the phone looks, and says so', () async {
      final server = ServerLookup(paired: false);
      final (got, door) = await ask(server, books());
      expect(server.asked, 0);
      expect(got.first.title, 'Fooled by Randomness');
      expect(door.foundByPhone, isTrue);
    });

    for (final (why, failure, status) in const [
      ('unreachable', ApiFailure.network, null),
      ('slow', ApiFailure.timeout, null),
      ('broken', ApiFailure.server, 502),
      ('busy', ApiFailure.rateLimited, 429),
    ]) {
      test('a server that is $why leaves it to the phone', () async {
        final (got, door) = await ask(
          ServerLookup(
            fails: ServerException('x', failure: failure, status: status),
          ),
          books(),
        );
        expect(got, isNotEmpty);
        expect(door.foundByPhone, isTrue);
      });
    }

    for (final (failure, status) in const [
      (ApiFailure.server, 400),
      (ApiFailure.server, 404),
      (ApiFailure.unauthorised, 401),
      (ApiFailure.forbidden, 403),
    ]) {
      test('a refusal ($status) is the server\'s answer', () async {
        final web = books();
        await expectLater(
          ask(
            ServerLookup(
              fails: ServerException('no', failure: failure, status: status),
            ),
            web,
          ),
          throwsA(isA<ServerException>()),
        );
        expect(web.asked, isEmpty);
      });
    }

    test('offline says it is offline', () async {
      final web = FakeWeb({'': (_) => throw http.ClientException('no route')});
      await expectLater(
        ask(ServerLookup(paired: false), web),
        throwsA(
          isA<LookupProblem>().having(
            (e) => e.message,
            'message',
            contains('No connection'),
          ),
        ),
      );
    });
  });

  group('films, shows and games', () {
    Future<List<WorkMatch>> find(
      WorkKind kind,
      FakeWeb web, [
      Map<String, String>? keys,
    ]) => FallbackWorkLookup(
      ServerLookup(paired: false),
      phone(web, keys),
    ).find(kind, 'The Matrix');

    test('with no key the film is said to need one', () async {
      final web = FakeWeb({});
      await expectLater(
        find(WorkKind.film, web),
        throwsA(
          isA<LookupProblem>()
              .having((e) => e.needsKey, 'needsKey', isTrue)
              .having((e) => e.message, 'message', contains('TheTVDB or TMDB')),
        ),
      );
      expect(web.asked, isEmpty);
    });

    test('a failing source does not stop the other', () async {
      final got = await find(
        WorkKind.film,
        FakeWeb({
          'thetvdb.com': status(500),
          'themoviedb.org': json(tmdbResults),
        }),
        {SupplierField.tvdbKey: 'a', SupplierField.tmdbKey: 'b'},
      );
      expect(got.map((m) => m.year), [1999, 2003]);
    });

    test('a game is asked of Wikidata with no IGDB key', () async {
      final web = FakeWeb({
        'wikidata.org': json({
          'query': {'search': []},
        }),
      });
      await expectLater(
        find(WorkKind.game, web),
        throwsA(
          isA<LookupProblem>().having((e) => e.needsKey, 'needsKey', isTrue),
        ),
      );
      expect(web.urls.single.host, 'www.wikidata.org');
    });
  });

  group('covers', () {
    late AppController unpaired;
    setUp(() async {
      unpaired = await controller(FakeServer(), paired: false);
    });

    FallbackCoverSearch door(FakeWeb web, [Map<String, String>? keys]) =>
        FallbackCoverSearch(PairedCoverSearch(unpaired), phone(web, keys));

    test(
      'the catalogues first, then Amazon by ISBN; Google only when asked',
      () async {
        final web = FakeWeb({
          'googleapis.com': json(googleVolumes),
          'openlibrary.org': json(openLibraryDocs),
          'media-amazon.com': picture(2000),
          'images-na.ssl-images-amazon.com': picture(2000),
          'google.com/search': status(200),
          'amazon.com/s': status(200),
        });
        final found = await door(web).find(
          kind: WorkKind.book,
          title: 'Fooled by Randomness',
          isbn: '9780306406157',
        );
        expect(found.first.source, 'Google Books');
        expect(found.any((o) => o.url.contains('images-amazon')), isTrue);
        expect(web.urls.where((u) => u.path == '/search'), isEmpty);

        await door(web, {
          SupplierField.googleScrape: 'true',
        }).find(kind: WorkKind.book, title: 'Dune');
        expect(web.urls.where((u) => u.path == '/search'), isNotEmpty);
      },
    );

    test(
      'a chosen picture is fetched by the phone, and only a picture',
      () async {
        final web = FakeWeb({
          'googleapis.com': json(googleVolumes),
          'openlibrary.org': json(openLibraryDocs),
          'books.google.com': picture(),
        });
        final search = door(web);
        final found = await search.find(kind: WorkKind.book, title: 'Dune');
        expect((await search.download(found.first.url)).length, 603);
        web.routes['books.google.com'] = json('<html>');
        await expectLater(
          search.download(found.first.url),
          throwsA(isA<ServerException>()),
        );
      },
    );
  });

  group('a work of the phone\'s own', () {
    late MemoryLibrary lib;
    late Covers covers;

    Future<Work> add(WorkKind kind, String title, {String creator = ''}) async {
      lib = MemoryLibrary();
      covers = Covers();
      return lib.addWork(WorkDraft(title: title, kind: kind, creator: creator));
    }

    test(
      'linking a book keeps its ids; checking and applying fills it',
      () async {
        final w = await add(WorkKind.book, 'Fooled by Randomness');
        final web = FakeWeb({
          'googleapis.com/books/v1/volumes/vol1': json(
            '{"id":"vol1","volumeInfo":{"title":"Fooled by Randomness","description":"On luck.",'
            '"authors":["Nassim Taleb"],"publishedDate":"2004","categories":["Business"]}}',
          ),
          'googleapis.com': json(googleVolumes),
          'openlibrary.org': json(openLibraryDocs),
          'books.google.com': picture(),
        });
        final server = await controller(FakeServer(), paired: false);
        final checks = PhoneChecks(phone(web), lib, covers);
        final edit = FallbackWorkEdit(PairedWorkEdit(server), checks);
        final found = await edit.findSources(w);
        expect(edit.foundByPhone, isTrue);
        await edit.linkSource(
          w,
          found.firstWhere((c) => c.googleId.isNotEmpty),
        );
        var held = (await lib.work(w.id))!;
        expect(held.details.lookupIds['google'], 'vol1');

        final meta = FallbackMetadataService(FakeMetadata(), checks);
        final items = await meta.check([
          GapWork(kind: 'book', id: w.id, title: w.title, local: true),
        ], offers: true);
        expect(items.single.checked, isTrue);
        final set = {for (final d in items.single.diffs) d.field: d.fresh};
        expect(set['description'], 'On luck.');
        final said = await meta.apply([
          ApplyItem(
            type: 'book',
            id: w.id,
            set: set,
            expect: {for (final d in items.single.diffs) d.field: d.stored},
          ),
        ]);
        expect(said.single.ok, isTrue);
        held = (await lib.work(w.id))!;
        expect(held.details.description, 'On luck.');
        expect(held.year, 2004);
      },
    );

    test('linking a film pulls its record and poster onto the phone', () async {
      final w = await add(WorkKind.film, 'The Matrix');
      final web = FakeWeb({
        '/3/search/movie': json(tmdbResults),
        '/3/movie/603': json(tmdbRecord),
        'image.tmdb.org': picture(),
      });
      final checks = PhoneChecks(
        phone(web, {SupplierField.tmdbKey: 'k'}),
        lib,
        covers,
      );
      final edit = FallbackWorkEdit(
        PairedWorkEdit(await controller(FakeServer(), paired: false)),
        checks,
      );
      await edit.linkSource(w, (await edit.findSources(w)).first);
      final held = (await lib.work(w.id))!;
      expect(held.creator, 'Lana Wachowski');
      expect(held.year, 1999);
      expect(held.details.description, 'Neo.');
      expect(held.details.genres, ['Action', 'Science Fiction']);
      expect(held.details.lookupIds['tmdb'], '603');
      expect(covers.kept[held.cover], isNotNull);
    });

    test('a cover from a link is fetched and kept here', () async {
      final w = await add(WorkKind.book, 'Walden');
      final web = FakeWeb({'example.org/a.jpg': picture()});
      final edit = FallbackWorkEdit(
        PairedWorkEdit(await controller(FakeServer(), paired: false)),
        PhoneChecks(phone(web), lib, covers),
      );
      final name = await edit.setCoverFromLink(w, 'https://example.org/a.jpg');
      expect(covers.kept[name], isNotNull);
      await edit.clearCover(w);
    });
  });

  group('what was looked up goes up with a new work', () {
    test('the ids it was linked by are kept with the record', () {
      final back = WorkDetails.fromJson(
        jsonDecode(
          jsonEncode(const WorkDetails(lookupIds: {'tmdb': '603'}).toJson()),
        ),
      );
      expect(back.lookupIds, {'tmdb': '603'});
      // a record the server sends names none, and does not take them away
      expect(
        WorkDetails.fromServer({'description': 'Neo.'})
            .mergedOver(back)
            .lookupIds,
        {'tmdb': '603'},
      );
    });

    test('its details are sent, and never a supplier\'s id', () async {
      final server = FakeServer();
      final c = await controller(server);
      final lib = MemoryLibrary();
      final w = await lib.addWork(
        const WorkDraft(title: 'Walden', kind: WorkKind.book),
      );
      await lib.setWorkDetails(
        w.id,
        const WorkDetails(
          description: 'A pond.',
          genres: ['Nature'],
          series: 'Essays #2',
          pages: 224,
          isbn: '9780306406157',
          lookupIds: {'google': 'vol1'},
        ),
      );
      await PushSync(lib, c).push(serverTwins: false);
      final sent = server.created['/books']!.single;
      expect(sent['description'], 'A pond.');
      expect(sent['genres'], ['Nature']);
      expect((sent['series'], sent['series_index']), ('Essays', 2));
      expect(sent['pages'], 224);
      expect(sent['isbn'], '9780306406157');
      expect(sent.containsKey('google_id'), isFalse);
      expect(sent.containsKey('source'), isFalse);
    });
  });
}
