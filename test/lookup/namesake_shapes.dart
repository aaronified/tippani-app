// Three names as the real suppliers answered for them on 29 December 2026 (public figures; the titles are the ones
// each record lists): a poet whose catalogue keeps eight empty copies of him, an astrophysicist with two, and a
// revolutionary among real namesakes. No test may reach the network, so the addresses are answered here.
import 'package:http/http.dart' as http;

import 'fake_web.dart';

/// An Open Library author record.
typedef Held = ({
  String id,
  String name,
  int born,
  int died,
  String item,
  List<String> works,
});

Held held(
  String id,
  String name, {
  int born = 0,
  int died = 0,
  String item = '',
  List<String> works = const [],
}) => (id: id, name: name, born: born, died: died, item: item, works: works);

Map<String, Object?> _claim(Object value) => {
  'mainsnak': {
    'datavalue': {'value': value},
  },
};

/// A Wikidata item for a person.
Map<String, Object?> item(
  String name,
  String about, {
  int born = 0,
  int died = 0,
  String openLibrary = '',
}) => {
  'labels': {
    'en': {'language': 'en', 'value': name},
  },
  'descriptions': {
    'en': {'language': 'en', 'value': about},
  },
  'claims': {
    'P31': [
      _claim({'id': 'Q5'}),
    ],
    if (born != 0)
      'P569': [
        _claim({'time': '+$born-01-01T00:00:00Z', 'precision': 9}),
      ],
    if (died != 0)
      'P570': [
        _claim({'time': '+$died-01-01T00:00:00Z', 'precision': 9}),
      ],
    if (openLibrary.isNotEmpty) 'P648': [_claim(openLibrary)],
  },
};

/// The web that knows [records] on Open Library and [items] on Wikidata.
FakeWeb shape(List<Held> records, Map<String, Map<String, Object?>> items) {
  http.Response entities(http.Request request) {
    final ids = (request.url.queryParameters['ids'] ?? '').split('|');
    return json({
      'entities': {
        for (final id in ids)
          if (items[id] != null) id: items[id],
      },
    })(request);
  }

  String year(int y) => y == 0 ? '' : '$y';
  return FakeWeb({
    'search/authors.json': json({
      'docs': [
        for (final r in records)
          {
            'key': r.id,
            'name': r.name,
            if (r.born != 0) 'birth_date': year(r.born),
            if (r.died != 0) 'death_date': year(r.died),
            'work_count': r.works.length,
          },
      ],
    }),
    for (final r in records) ...{
      '/authors/${r.id}/works.json': json({
        'entries': [
          for (final w in r.works) {'title': w},
        ],
      }),
      '/authors/${r.id}.json': json({
        'name': r.name,
        if (r.born != 0) 'birth_date': year(r.born),
        if (r.died != 0) 'death_date': year(r.died),
        if (r.item.isNotEmpty) 'remote_ids': {'wikidata': r.item},
      }),
    },
    'wbsearchentities': json({
      'search': [
        for (final id in items.keys) {'id': id},
      ],
    }),
    'wbgetentities': entities,
    'prop=extracts': json({
      'query': {'pages': <Object?>[]},
    }),
    'EntityData/': json({'entities': <String, Object?>{}}),
    'property=P109': json({'claims': <String, Object?>{}}),
  });
}

const tagore = 'Rabindranath Tagore';

FakeWeb rabindranathTagore() => shape(
  [
    held(
      'OL1770A',
      tagore,
      born: 1861,
      died: 1941,
      item: 'Q7241',
      works: ['Gitanjali', 'The Home and the World'],
    ),
    held('OL16803667A', tagore, died: 1941, works: ['A casa e o mundo']),
    held('OL15279264A', tagore, works: ['Skeppsbrottet']),
    held('OL15385783A', tagore, works: ['Letters From Russia']),
    held('OL15313166A', 'rabindranath tagore', works: ['gitanjali']),
    held('OL15279867A', 'Rabindranath tagore', works: ['The gardener']),
    held('OL15356863A', 'RABINDRANATH TAGORE', works: ['CREATIVE UNITY']),
    held('OL15356869A', 'Rabindranath Tagore.', works: ['Creative Unity']),
    held('OL16976770A', 'rabindranath tagore', works: ['chaturanga']),
  ],
  {
    'Q7241': item(
      tagore,
      'Bengali poet, philosopher and polymath',
      born: 1861,
      died: 1941,
      openLibrary: 'OL1770A',
    ),
  },
);

const sagan = 'Carl Sagan';

/// With [listed], the astrophysicist's own record lists "Cosmos" as well as the bare copy does.
FakeWeb carlSagan({bool listed = true}) => shape(
  [
    held(
      'OL450295A',
      sagan,
      born: 1934,
      died: 1996,
      item: 'Q410',
      works: ['O ponto azul-claro', if (listed) 'Cosmos'],
    ),
    held('OL16682820A', sagan, works: ['Cosmos', 'Other Worlds']),
    held('OL16886368A', sagan, works: ['Contacto']),
  ],
  {
    'Q410': item(
      sagan,
      'American astrophysicist',
      born: 1934,
      died: 1996,
      openLibrary: 'OL450295A',
    ),
  },
);

const bhagat = 'Bhagat Singh';

FakeWeb bhagatSinghAsFound() => shape(
  [
    held(
      'OL4769985A',
      bhagat,
      born: 1907,
      died: 1931,
      item: 'Q377808',
      works: ['Bhagat Singh Jail Note Book', 'Keno Ami Nastik'],
    ),
    held(
      'OL820117A',
      bhagat,
      works: ['Jail Diary', 'Why I Am an Atheist and Other Writings'],
    ),
    held('OL5198980A', 'Bhagat Singh.', works: ['Shishugeet']),
    held('OL6600191A', bhagat, born: 1965, works: ['Celebrating nature']),
    held('OL14995950A', 'Bhagat SINGH', works: ['Why I Am an Atheist']),
  ],
  {
    'Q377808': item(
      bhagat,
      'Indian revolutionary',
      born: 1907,
      died: 1931,
      openLibrary: 'OL4769985A',
    ),
    'Q75591643': item(bhagat, '(born 1977)', born: 1977),
    'Q109462393': item(bhagat, 'Indian businessperson', born: 1982),
    'Q102129153': item(bhagat, 'Ph.D. University of Illinois 1971'),
    'Q90139388': item(bhagat, 'researcher'),
    'Q65223898': item(bhagat, 'recipient of Vir Chakra'),
  },
);
