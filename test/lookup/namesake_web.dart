// Three people called Bhagat Singh, as the suppliers have them (public figures and made-up namesakes): the
// revolutionary, whom Open Library and Wikidata both know and tie together by id, an actor only Wikidata knows, and a
// writer only Open Library knows. No test may reach the network, so the addresses are answered here.
import 'package:http/http.dart' as http;

import 'fake_web.dart';

Map<String, Object?> _claim(Object value) => {
  'mainsnak': {
    'datavalue': {'value': value},
  },
};

Map<String, Object?> _time(int year) =>
    _claim({'time': '+$year-01-01T00:00:00Z', 'precision': 9});

Map<String, Object?> _item(
  String about, {
  required int born,
  int? died,
  String openLibrary = '',
  String signature = '',
  String article = '',
}) => {
  'labels': {
    'en': {'language': 'en', 'value': 'Bhagat Singh'},
  },
  'descriptions': {
    'en': {'language': 'en', 'value': about},
  },
  'claims': {
    'P31': [
      _claim({'id': 'Q5'}),
    ],
    'P569': [_time(born)],
    if (died != null) 'P570': [_time(died)],
    if (openLibrary.isNotEmpty) 'P648': [_claim(openLibrary)],
    if (signature.isNotEmpty) 'P109': [_claim(signature)],
  },
  if (article.isNotEmpty)
    'sitelinks': {
      'enwiki': {'title': article},
    },
};

final _items = {
  'Q100': _item(
    'Indian revolutionary',
    born: 1907,
    died: 1931,
    openLibrary: 'OL10A',
    signature: 'Bhagat Singh signature.svg',
    article: 'Bhagat Singh',
  ),
  'Q300': _item('Indian actor', born: 1948),
};

http.Response _entities(http.Request request) {
  final ids = (request.url.queryParameters['ids'] ?? '').split('|');
  return json({
    'entities': {
      for (final id in ids)
        if (_items[id] != null) id: _items[id],
    },
  })(request);
}

FakeWeb bhagatSingh() => FakeWeb({
  'search/authors.json': json({
    'docs': [
      {
        'key': 'OL10A',
        'name': 'Bhagat Singh',
        'birth_date': '1907',
        'death_date': '1931',
        'work_count': 20,
      },
      {'key': 'OL11A', 'name': 'Bhagat Singh', 'work_count': 1},
    ],
  }),
  '/authors/OL10A/works.json': json({
    'entries': [
      {'title': 'Why I Am an Atheist'},
      {'title': 'The Jail Notebook'},
    ],
  }),
  '/authors/OL11A/works.json': json({
    'entries': [
      {'title': 'Punjabi Folk Tales'},
    ],
  }),
  '/authors/OL10A.json': json({
    'name': 'Bhagat Singh',
    'birth_date': '1907',
    'death_date': '1931',
    'photos': [5],
    'remote_ids': {'wikidata': 'Q100'},
  }),
  '/authors/OL11A.json': json({'name': 'Bhagat Singh', 'birth_date': '1960'}),
  'wbsearchentities': json({
    'search': [
      {'id': 'Q100'},
      {'id': 'Q300'},
    ],
  }),
  'wbgetentities': _entities,
  'prop=extracts': json({
    'query': {
      'pages': [
        {
          'title': 'Bhagat Singh',
          'extract': 'Bhagat Singh was an Indian revolutionary.',
        },
      ],
    },
  }),
  'EntityData/Q100.json': json({
    'entities': {'Q100': _items['Q100']},
  }),
  'property=P109': json({
    'claims': {
      'P109': [_claim('Bhagat Singh signature.svg')],
    },
  }),
  'covers.openlibrary.org': picture(),
  'Special:FilePath': picture(),
});
