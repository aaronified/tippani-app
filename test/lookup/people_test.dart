// People the phone looks up: which source answers for which role, what is kept, and how it is filed on the server
// without overwriting or doubling anything (ADR-0157). It knows the service's own calls and the fake suppliers'
// addresses, since which side was asked and what was written are what is being held.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/api/api_client.dart' show ApiFailure;
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/people.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/people/people_service.dart';

import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, phone;
import 'fake_web.dart';

/// The server's people, as far as these calls go.
class People implements PeopleService {
  People({this.records = const {}});

  Map<int, PersonDetail> records;
  bool paired = true;
  ServerException? fails;

  final calls = <String>[];
  PersonEdit? saved;

  void _call(String what) {
    calls.add(what);
    if (fails != null) throw fails!;
  }

  @override
  bool get available => paired;
  @override
  Future<PersonDetail?> person(int id) async {
    _call('person $id');
    return records[id];
  }

  @override
  Future<CharacterDetail?> character(int id) async => null;
  @override
  Future<PersonDetail?> save(int id, PersonEdit edit) async {
    _call('save $id');
    saved = edit;
    return records[id];
  }

  @override
  Future<void> uploadPortrait(int id, Uint8List bytes, String name) async =>
      _call('portrait $id');
  @override
  Future<void> setPortraitFromLink(int id, String url) async => _call('link');
  @override
  Future<void> clearPortrait(int id) async => _call('clear $id');
  @override
  Future<String> fetch(int id) async {
    _call('fetch $id');
    return 'Found nothing new.';
  }

  @override
  Future<void> uploadSignature(
    int id,
    Uint8List bytes,
    String name, {
    String source = '',
  }) async => _call('signature $id $source');
  @override
  Future<Uint8List?> lookUpSignature(int id) async {
    _call('find signature $id');
    return null;
  }

  @override
  Future<void> clearSignature(int id) async => _call('clear signature $id');
  @override
  Future<int> ensure(String kind, String name) async {
    _call('ensure $kind $name');
    return 5;
  }
}

const unreachable = ServerException('x', failure: ApiFailure.network);

/// Two David Reichs, the second of whom wrote the book the reader has.
FakeWeb openLibrary() => FakeWeb({
  'search/authors.json': json({
    'docs': [
      {'key': 'OL1A', 'name': 'David Reich', 'work_count': 40},
      {'key': 'OL2A', 'name': 'David Reich', 'work_count': 3},
    ],
  }),
  '/authors/OL1A.json': json(<String, Object?>{}),
  'wbsearchentities': json({'search': <Object?>[]}),
  'wbgetentities': json({'entities': <String, Object?>{}}),
  '/authors/OL1A/works.json': json({
    'entries': [
      {'title': 'Cooking'},
    ],
  }),
  '/authors/OL2A/works.json': json({
    'entries': [
      {'title': 'Who We Are and How We Got Here'},
    ],
  }),
  '/authors/OL2A.json': json({
    'bio': {'type': '/type/text', 'value': 'A geneticist.'},
    'birth_date': '14 July 1974',
    'photos': [-1, 99],
    'remote_ids': {'wikidata': 'Q9'},
  }),
  'EntityData/Q9.json': json({
    'entities': {
      'Q9': {
        'sitelinks': {
          'enwiki': {'title': 'David Reich (geneticist)'},
        },
      },
    },
  }),
  'property=P109': json({
    'claims': {
      'P109': [
        {
          'mainsnak': {
            'datavalue': {'value': 'Reich signature.svg'},
          },
        },
      ],
    },
  }),
  'covers.openlibrary.org': picture(),
  'Special:FilePath': picture(),
});

void main() {
  test('namesakes are told apart by the reader\'s own book', () async {
    final web = openLibrary();
    final got = await findPerson(phone(web), 'author', 'David Reich', [
      'Who We Are and How We Got Here: Ancient DNA',
    ]);
    expect(got.bio, 'A geneticist.');
    expect(got.born, '1974');
    expect(got.portrait, 'https://covers.openlibrary.org/a/id/99-L.jpg');
    expect(got.signature, contains('Reich%20signature.svg'));
    expect(got.links['openlibrary'], 'https://openlibrary.org/authors/OL2A');
    expect(
      got.links['wikipedia'],
      'https://en.wikipedia.org/wiki/David_Reich_(geneticist)',
    );
  });

  test('an actor is TMDB\'s, and needs its key', () async {
    final web = FakeWeb({});
    await expectLater(
      findPerson(phone(web), 'actor', 'Orson Welles'),
      throwsA(
        isA<LookupProblem>().having((e) => e.needsKey, 'needsKey', isTrue),
      ),
    );
    expect(web.asked, isEmpty);

    final tmdb = FakeWeb({
      '/search/person': json({
        'results': [
          {'id': 40},
        ],
      }),
      '/person/40/external_ids': json({'imdb_id': 'nm0000080'}),
      '/person/40': json({
        'biography': 'An actor.',
        'birthday': '1915-05-06',
        'deathday': '1985-10-10',
        'profile_path': '/w.jpg',
      }),
    });
    final got = await findPerson(
      phone(tmdb, {SupplierField.tmdbKey: 'k'}),
      'actor',
      'Orson Welles',
    );
    expect((got.born, got.died), ('1915', '1985'));
    expect(got.links['imdb'], 'https://www.imdb.com/name/nm0000080/');
    expect(got.portrait, endsWith('/w.jpg'));
    expect(got.signature, isEmpty);
  });

  test('a studio is IGDB\'s company of exactly that name', () async {
    final web = FakeWeb({
      'id.twitch.tv': json({'access_token': 't', 'expires_in': 3600}),
      '/v4/companies': json([
        {'name': 'Larian Studios Spain', 'url': 'https://x'},
        {
          'name': 'Larian Studios',
          'url': 'https://www.igdb.com/companies/larian',
          'logo': {'image_id': 'abc'},
          'websites': [
            {'category': 1, 'url': 'https://larian.com'},
          ],
        },
      ]),
    });
    final got = await findPerson(
      phone(web, {
        SupplierField.igdbClientId: 'i',
        SupplierField.igdbSecret: 's',
      }),
      'studio',
      'Larian Studios',
    );
    expect(got.links, {
      'igdb': 'https://www.igdb.com/companies/larian',
      'official': 'https://larian.com',
    });
    expect(got.portrait, contains('abc'));
  });

  group('through the pages\' service', () {
    late MemoryLibrary lib;
    late Covers covers;
    late KeptPeople kept;
    late People server;

    FallbackPeopleService service(FakeWeb web) => FallbackPeopleService(
      server,
      phone(web),
      kept,
      library: lib,
      covers: covers,
      send: () => kept.send(server),
    );

    setUp(() async {
      lib = MemoryLibrary();
      await lib.addWork(
        const WorkDraft(
          title: 'Who We Are and How We Got Here',
          kind: WorkKind.book,
          creator: 'David Reich',
        ),
      );
      covers = Covers();
      kept = KeptPeople(read: (name) async => covers.kept[name]);
      server = People(
        records: {
          5: const PersonDetail(
            id: 5,
            name: 'David Reich',
            kinds: ['author'],
            bio: 'Typed by the reader.',
          ),
        },
      );
    });

    test('a server that answers has the last word', () async {
      final web = openLibrary();
      final door = service(web);
      await door.person(5);
      expect(await door.fetch(5), 'Found nothing new.');
      expect(door.foundByPhone, isFalse);
      expect(web.asked, isEmpty);
    });

    test('a refusal is not the phone\'s to get round', () async {
      final door = service(openLibrary());
      await door.person(5);
      server.fails = const ServerException(
        'no',
        failure: ApiFailure.forbidden,
        status: 403,
      );
      await expectLater(door.fetch(5), throwsA(isA<ServerException>()));
    });

    test(
      'found with the server out of reach, filed later into the gaps only',
      () async {
        final door = service(openLibrary());
        await door.person(5);
        server.fails = unreachable;
        await door.fetch(5);
        expect(door.foundByPhone, isTrue);
        expect(kept.unsent, 1);

        server
          ..fails = null
          ..calls.clear();
        await kept.send(server);
        expect(server.calls, [
          'person 5',
          'save 5',
          'portrait 5',
          'signature 5 wikidata',
        ]);
        expect(server.saved!.bio, isNull);
        expect(server.saved!.born, '1974');
        expect(kept.unsent, 0);
        server.calls.clear();
        await kept.send(server);
        expect(server.calls, isEmpty);
      },
    );

    test('a name with no record is made one, once', () async {
      final door = service(openLibrary());
      server.fails = unreachable;
      await door.lookUp('author', 'David Reich');
      expect(kept.unsent, 1);
      server
        ..fails = null
        ..records = {5: const PersonDetail(id: 5, name: 'David Reich')}
        ..calls.clear();
      await kept.send(server);
      await kept.send(server);
      expect(server.calls.where((c) => c.startsWith('ensure')), [
        'ensure author David Reich',
      ]);
    });

    test('what the server will not take is said, not tried for ever', () async {
      final door = service(openLibrary());
      server.paired = false;
      await door.lookUp('author', 'David Reich');
      server
        ..paired = true
        ..fails = const ServerException(
          'no such kind',
          failure: ApiFailure.forbidden,
          status: 400,
        );
      final told = <RefusedWrite>[];
      await kept.send(server, dropped: (r) async => told.addAll(r));
      expect(told.single.name, 'David Reich');
      expect(kept.unsent, 0);
    });

    test('a portrait the reader takes away stays away', () async {
      final door = service(openLibrary());
      await door.person(5);
      server.paired = false;
      await door.lookUp('author', 'David Reich');
      expect(kept.find('david reich')!.portrait, isNotEmpty);
      await door.clearPortrait(5);
      expect(kept.find('David Reich')!.portrait, isEmpty);
    });

    test('the role in the library says where to look', () async {
      await lib.addWork(
        const WorkDraft(
          title: 'Divinity',
          kind: WorkKind.game,
          creator: 'Larian Studios',
        ),
      );
      final door = service(FakeWeb({}));
      expect(await door.roleOf('David Reich', 'speaker'), 'author');
      expect(await door.roleOf('Larian Studios', 'author'), 'studio');
      expect(await door.roleOf('Nobody', 'speaker'), 'speaker');
    });
  });

  test('what was found is still there the next time', () async {
    final dir = await Directory.systemTemp.createTemp('kept');
    addTearDown(() => dir.delete(recursive: true));
    Future<File> file() async => File('${dir.path}/kept_people.json');
    final first = KeptPeople(file: file);
    await first.put(
      const KeptPerson(name: 'Anna', kind: 'author', born: '1900'),
    );
    final again = KeptPeople(file: file);
    await again.ready;
    expect(again.find('anna')!.born, '1900');
    await again.clear();
    final last = KeptPeople(file: file);
    await last.ready;
    expect(last.find('anna'), isNull);
  });
}
