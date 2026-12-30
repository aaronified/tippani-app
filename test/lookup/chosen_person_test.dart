// What a person the reader picked does to what was there (ADR-0164): fetched facts give way, the reader's own stay,
// and the server's word wins over a phone's. Also the speaker only TMDB knows, and an actor's lines beside a
// question. It knows the lookup service's calls, what each side was sent and the fake suppliers' addresses, since what
// is kept and written is what is being held.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/lookup/phone_choices.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, phone;
import 'fake_web.dart';
import 'namesake_web.dart';
import 'people_test.dart' show People;

const _name = 'Bhagat Singh';
const _article = 'https://en.wikipedia.org/wiki/Bhagat_Singh';
const _mine = 'https://example.org/my-notes';
const _actorPage = 'https://www.wikidata.org/wiki/Q300';

/// The record of the revolutionary, with a link the reader typed among the fetched ones.
const _record = PersonDetail(
  id: 5,
  name: _name,
  bio: 'A revolutionary.',
  born: '1907',
  died: '1931',
  links: '$_mine\n$_article\nhttps://openlibrary.org/authors/OL10A',
  linkSources: {_mine: 'manual', _article: 'openlibrary'},
  source: 'openlibrary',
  sourceId: 'OL10A',
  image: 'mine.jpg',
  imageSource: 'manual',
  signature: 'old.png',
  signatureSource: 'wikidata',
);

/// The actor of the name, picked on this phone and not yet given to the server.
const _picked = KeptPerson(
  name: _name,
  kind: 'speaker',
  serverId: 5,
  born: '1948',
  links: {'wikidata': _actorPage},
  chosen: true,
);

Future<(FallbackPeopleService, People, KeptPeople)> _service(
  PersonDetail record,
  KeptPerson held,
) async {
  final server = People(records: {5: record});
  final kept = KeptPeople();
  await kept.put(held);
  final web = FakeWeb({});
  return (
    FallbackPeopleService(
      server,
      phone(web),
      kept,
      library: MemoryLibrary(),
      covers: Covers(),
    ),
    server,
    kept,
  );
}

/// A web where Open Library and Wikidata know nobody, and TMDB has [people] (id to name).
FakeWeb _onlyTmdb(Map<int, String> people) => FakeWeb({
  'search/authors.json': json({'docs': <Object?>[]}),
  'wbsearchentities': json({'search': <Object?>[]}),
  '/search/person': json({
    'results': [
      for (final e in people.entries) {'id': e.key, 'name': e.value},
    ],
  }),
  for (final e in people.entries)
    '/person/${e.key}?': json({
      'name': e.value,
      'biography': 'Biography ${e.key}.',
      'birthday': '19${e.key}-01-01',
    }),
  'covers.openlibrary.org': picture(),
});

(PhoneChoices, KeptPeople, FallbackPeopleService) _phone(
  FakeWeb web, {
  MemoryLibrary? library,
  Map<String, String>? keys,
}) {
  final lib = library ?? MemoryLibrary();
  final kept = KeptPeople();
  final choices = PhoneChoices(phone(web, keys), lib, kept: kept);
  return (
    choices,
    kept,
    FallbackPeopleService(
      People()..paired = false,
      phone(web, keys),
      kept,
      library: lib,
      choices: choices,
    ),
  );
}

const _tmdbKey = {SupplierField.tmdbKey: 'k'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a chosen person', () {
    test('takes the place of everything fetched, empty values too, and keeps '
        'what the reader typed or uploaded', () async {
      final (service, _, _) = await _service(_record, _picked);
      final p = (await service.person(5))!;
      expect((p.born, p.died, p.bio), ('1948', '', ''));
      expect(p.links, '$_mine\n$_actorPage');
      expect(p.image, 'mine.jpg');
      expect(p.signature, '');
    });

    test(
      'fills only the gaps of a record nothing was ever fetched for',
      () async {
        final (service, _, _) = await _service(
          const PersonDetail(id: 5, name: _name, bio: 'Typed by me.'),
          const KeptPerson(
            name: _name,
            kind: 'speaker',
            serverId: 5,
            born: '1948',
            chosen: true,
            first: true,
          ),
        );
        final p = (await service.person(5))!;
        expect((p.bio, p.born), ('Typed by me.', '1948'));
      },
    );

    test(
      'leaves what the reader changes after choosing as they left it',
      () async {
        final (service, server, _) = await _service(_record, _picked);
        await service.person(5);
        server.records = {
          5: const PersonDetail(
            id: 5,
            name: _name,
            bio: 'Mine now.',
            sourceId: 'OL10A',
            source: 'openlibrary',
            signature: 'new.png',
            signatureSource: 'wikidata',
          ),
        };
        await service.save(5, const PersonEdit(bio: 'Mine now.'));
        await service.uploadSignature(
          5,
          (await service.lookUpSignature(5)) ?? _bytes,
          'signature.png',
          source: 'wikidata',
        );
        final p = (await service.person(5))!;
        expect((p.bio, p.signature, p.born), ('Mine now.', 'new.png', '1948'));
      },
    );
  });

  test(
    'what was found by name is not filed over a question the server asks',
    () async {
      final server = People(
        records: {
          5: const PersonDetail(
            id: 5,
            name: _name,
            choice: ChoiceRef(id: 40, state: 'waiting', options: 2),
          ),
        },
      );
      final kept = KeptPeople();
      await kept.put(
        const KeptPerson(name: _name, kind: 'speaker', born: '1907'),
      );
      await kept.send(server);
      expect(server.calls.where((c) => c.startsWith('save')), isEmpty);
      expect(kept.find(_name), isNull);
    },
  );

  test('a name the server identified meanwhile keeps the server\'s person, '
      'not the phone\'s answer', () async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer()..keepsChoices();
    final c = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
      clientFactory: server.factory,
    );
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await c.refresh();
    server.personDetails[5] = {
      'id': 5,
      'name': _name,
      'kinds': ['speaker'],
    };
    server.askable[5] = {
      'id': 40,
      'name': _name,
      'kind': 'speaker',
      'state': 'waiting',
      'person_id': 5,
      'works': <Object?>[],
      'options': <Object?>[],
      'link_kinds': ['wikidata'],
    };
    final (choices, kept, _) = _phone(bhagatSingh());
    ChoiceAsked? asked;
    try {
      await choices.resolve('speaker', _name, serverId: 5);
    } on ChoiceAsked catch (e) {
      asked = e;
    }
    final q = (await choices.choice(asked!.key))!;
    await choices.answer(q, PickOption(q.options.first.id));
    // the website answered it while the phone was away
    server.personDetails[5]!.addAll({
      'source': 'wikidata',
      'source_id': 'Q300',
    });
    await choices.sendTo(PairedPeopleService(c), ServerChoices(c));
    expect(server.choiceAnswers, isEmpty);
    expect(kept.find(_name), isNull);
  });

  group('a speaker Open Library and Wikidata do not know', () {
    test('is taken where TMDB has one person of exactly that name', () async {
      final (_, kept, service) = _phone(
        _onlyTmdb({40: 'Nobody Else', 50: _name}),
        keys: _tmdbKey,
      );
      await service.lookUp('speaker', _name);
      expect(kept.find(_name)!.born, '1950');
      expect(kept.find(_name)!.bio, 'Biography 50.');
    });

    test(
      'is asked about where TMDB has several, and nothing is filled',
      () async {
        final (choices, kept, service) = _phone(
          _onlyTmdb({40: _name, 50: _name}),
          keys: _tmdbKey,
        );
        await expectLater(
          service.lookUp('speaker', _name),
          throwsA(isA<ChoiceAsked>()),
        );
        expect(kept.find(_name), isNull);
        final row = (await choices.waiting()).single;
        final q = (await choices.choice(row.key))!;
        expect(q.options.map((o) => o.born), ['1940', '1950']);
      },
    );

    test('is not given whoever TMDB\'s search puts first', () async {
      final (_, kept, service) = _phone(
        _onlyTmdb({40: 'Bhagat Singh Thind'}),
        keys: _tmdbKey,
      );
      await expectLater(
        service.lookUp('speaker', _name),
        throwsA(isA<NothingFound>()),
      );
      expect(kept.find(_name), isNull);
    });
  });

  test(
    'a question about an actor counts and quotes the lines their part says',
    () async {
      final lib = MemoryLibrary();
      final film = await lib.addWork(
        const WorkDraft(title: 'Shaheed', kind: WorkKind.film),
      );
      await lib.setWorkDetails(
        film.id,
        const WorkDetails(
          cast: [
            CastMember(character: 'Sukhdev', actor: _name),
            CastMember(character: 'Rajguru', actor: 'Someone Else'),
          ],
        ),
      );
      for (final (speaker, text) in const [
        ('Sukhdev', 'We go together.'),
        ('Rajguru', 'Not without me.'),
        ('Sukhdev', 'Inquilab.'),
      ]) {
        await lib.addQuote(
          QuoteDraft(text: text, workId: film.id, speaker: speaker),
        );
      }
      final (choices, _, _) = _phone(
        _onlyTmdb({40: _name, 50: _name}),
        library: lib,
        keys: _tmdbKey,
      );
      ChoiceAsked? asked;
      try {
        await choices.resolve('actor', _name);
      } on ChoiceAsked catch (e) {
        asked = e;
      }
      final work = (await choices.choice(asked!.key))!.works.single;
      expect((work.role, work.quotes), ('actor', 2));
      expect(work.quote, anyOf('We go together.', 'Inquilab.'));
    },
  );

  test(
    'a studio\'s refused link names only the links a studio takes',
    () async {
      final web = FakeWeb({
        'id.twitch.tv': json({'access_token': 't', 'expires_in': 3600}),
        '/v4/companies': json([
          {'id': 1, 'name': 'Monolith', 'description': 'One in Washington.'},
          {'id': 2, 'name': 'Monolith', 'description': 'One in Tokyo.'},
        ]),
        'wbsearchentities': json({'search': <Object?>[]}),
      });
      final (choices, _, _) = _phone(
        web,
        keys: {SupplierField.igdbClientId: 'i', SupplierField.igdbSecret: 's'},
      );
      ChoiceAsked? asked;
      try {
        await choices.resolve('studio', 'Monolith');
      } on ChoiceAsked catch (e) {
        asked = e;
      }
      final q = (await choices.choice(asked!.key))!;
      final before = web.asked.length;
      for (final link in [
        'https://openlibrary.org/authors/OL10A',
        'https://example.com/x',
      ]) {
        await expectLater(
          choices.answer(q, PastedLink(link)),
          throwsA(
            isA<ServerException>().having(
              (e) => e.message,
              'message',
              'paste a Wikipedia or Wikidata link',
            ),
          ),
        );
      }
      expect(web.asked, hasLength(before));
    },
  );

  test('a link that leads to a person is no company', () async {
    final web = FakeWeb({
      'id.twitch.tv': json({'access_token': 't', 'expires_in': 3600}),
      '/v4/companies': json([
        {'id': 1, 'name': 'Monolith', 'description': 'One in Washington.'},
        {'id': 2, 'name': 'Monolith', 'description': 'One in Tokyo.'},
      ]),
      'wbsearchentities': json({'search': <Object?>[]}),
      'wbgetentities': json({
        'entities': {
          'Q42': {
            'claims': {
              'P31': [
                {
                  'mainsnak': {
                    'datavalue': {
                      'value': {'id': 'Q5'},
                    },
                  },
                },
              ],
            },
          },
        },
      }),
    });
    final (choices, _, _) = _phone(
      web,
      keys: {SupplierField.igdbClientId: 'i', SupplierField.igdbSecret: 's'},
    );
    ChoiceAsked? asked;
    try {
      await choices.resolve('studio', 'Monolith');
    } on ChoiceAsked catch (e) {
      asked = e;
    }
    final q = (await choices.choice(asked!.key))!;
    await expectLater(
      choices.answer(q, const PastedLink('https://www.wikidata.org/wiki/Q42')),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          'that link does not lead to a company',
        ),
      ),
    );
  });
}

final _bytes = Uint8List.fromList(jpeg(20));
