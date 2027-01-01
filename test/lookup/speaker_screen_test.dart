// A speaker Open Library and Wikidata call nobody exactly (ADR-0164): TMDB is asked for that name and only that name,
// whatever near names the others gave, and what TMDB names on Wikidata comes with them. It knows the lookup service's
// calls and the fake suppliers' addresses, since what was asked and what was kept are what is being held.
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/lookup/phone_choices.dart';
import 'package:tippani/metadata/supplier_keys.dart';

import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, phone;
import 'fake_web.dart';
import 'people_test.dart' show People;

const _name = 'Asha Devi';

(KeptPeople, FallbackPeopleService) _phone(FakeWeb web) {
  const keys = {SupplierField.tmdbKey: 'k'};
  final lib = MemoryLibrary();
  final kept = KeptPeople();
  final covers = Covers();
  return (
    kept,
    FallbackPeopleService(
      People()..paired = false,
      phone(web, keys),
      kept,
      library: lib,
      covers: covers,
      choices: PhoneChoices(phone(web, keys), lib, kept: kept, covers: covers),
    ),
  );
}

/// TMDB has one person of exactly the name, whom it names Q50 on Wikidata.
Map<String, Answer> _tmdbHasHer() => {
  '/search/person': json({
    'results': [
      {'id': 50, 'name': _name},
    ],
  }),
  '/person/50?': json({
    'name': _name,
    'biography': 'Known from the screen.',
    'birthday': '1971-05-02',
    'external_ids': {'wikidata_id': 'Q50'},
  }),
  'wbsearchentities': json({'search': <Object?>[]}),
  'wbgetentities': json({
    'entities': {
      'Q50': {
        'labels': {
          'en': {'language': 'en', 'value': _name},
        },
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
          'P109': [
            {
              'mainsnak': {
                'datavalue': {'value': 'Asha Devi signature.svg'},
              },
            },
          ],
        },
      },
    },
  }),
  'Special:FilePath': picture(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TMDB\'s person of exactly the name is taken over a near name Open '
      'Library gave, with what TMDB names on Wikidata', () async {
    final web = FakeWeb({
      'search/authors.json': json({
        'docs': [
          {
            'key': 'OL1A',
            'name': 'Asha Devi Rao',
            'birth_date': '1950',
            'work_count': 1,
          },
        ],
      }),
      '/authors/OL1A/works.json': json({
        'entries': [
          {'title': 'Another Life'},
        ],
      }),
      '/authors/OL1A.json': json({
        'name': 'Asha Devi Rao',
        'birth_date': '1950',
      }),
      ..._tmdbHasHer(),
    });
    final (kept, service) = _phone(web);
    await service.lookUp('speaker', _name);
    final her = kept.find(_name)!;
    expect((her.born, her.bio), ('1971', 'Known from the screen.'));
    expect(her.signature, isNotEmpty);
    expect(her.links.keys, containsAll(['tmdb', 'wikidata']));
  });
}
