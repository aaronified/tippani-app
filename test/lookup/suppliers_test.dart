// What this phone asks each supplier and what it reads from the answer, held to the server's own tests for the same
// suppliers (tippani, internal/metadata). It knows the suppliers' addresses and fields, which is the whole of what is
// being held: nothing on a screen shows the request.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/lookup/books.dart';
import 'package:tippani/lookup/films.dart';
import 'package:tippani/lookup/games.dart';
import 'package:tippani/lookup/isbn.dart';
import 'package:tippani/lookup/lookup_http.dart';

import 'fake_web.dart';

void main() {
  group('books', () {
    test('an ISBN makes one record of what both suppliers say', () async {
      final web = FakeWeb({
        'googleapis.com': json(googleVolumes),
        'openlibrary.org': json(openLibraryDocs),
      });
      final got = await searchBooks(
        LookupHttp(web.client),
        isbn: '9780306406157',
      );
      expect(web.urls.first.path, '/books/v1/volumes');
      expect(web.urls.first.queryParameters['q'], 'isbn:9780306406157');
      expect(web.urls.first.queryParameters.containsKey('key'), isFalse);
      expect(web.urls.last.queryParameters['isbn'], '9780306406157');
      expect(web.urls.last.queryParameters['limit'], '10');
      expect(got.hits, hasLength(1));
      final m = got.hits.single;
      expect(m.title, 'Fooled by Randomness');
      expect(m.author, 'Nassim Taleb, Second Author');
      expect(m.isbn13, '9780306406157');
      // the first publication, not the edition's year
      expect(m.publishedYear, 2001);
      expect(m.description, 'On luck.');
      expect(
        m.coverUrl,
        'https://books.google.com/thumb?id=vol1&fife=w1280-h1920',
      );
      expect(m.genres.length, greaterThanOrEqualTo(6));
      expect(m.genres.first, 'Business');
      expect((m.series, m.seriesIndex), ('Incerto', 2));
      expect((m.googleId, m.openLibraryId), ('vol1', '/works/OL123W'));
    });

    test('one supplier down leaves the other\'s answer', () async {
      final web = FakeWeb({
        'googleapis.com': status(500),
        'openlibrary.org': json(openLibraryDocs),
      });
      final got = await searchBooks(
        LookupHttp(web.client),
        isbn: '9780306406157',
      );
      expect(got.failed, isFalse);
      expect(got.hits.single.source, 'openlibrary');
    });

    test('a title is asked of both, and then without the author', () async {
      final web = FakeWeb({
        'googleapis.com': json({'items': []}),
        'openlibrary.org': json({'docs': []}),
      });
      await searchBooks(
        LookupHttp(web.client),
        title: 'the black swan',
        author: 'Taleb',
      );
      expect(web.urls.map((u) => u.queryParameters['q']).nonNulls, [
        'intitle:the black swan inauthor:Taleb',
        'intitle:the black swan',
      ]);
      expect(
        web.urls.where((u) => u.host == 'openlibrary.org').map(
          (u) => u.queryParameters['author'],
        ),
        ['Taleb', null],
      );
    });

    test('the named author\'s own book comes first', () async {
      final web = FakeWeb({
        'googleapis.com': json('''{"items":[
          {"id":"box","volumeInfo":{"title":"Frank Herbert's Dune Saga 6-Book Boxed Set","authors":["Frank Herbert"],"imageLinks":{"thumbnail":"http://books.google.com/thumb?id=box"}}},
          {"id":"guide","volumeInfo":{"title":"Dune (SparkNotes Literature Guide)","authors":["SparkNotes"],"imageLinks":{"thumbnail":"http://books.google.com/thumb?id=guide"}}},
          {"id":"novel","volumeInfo":{"title":"Dune","authors":["Frank Herbert"],"imageLinks":{"thumbnail":"http://books.google.com/thumb?id=novel"}}}
        ]}'''),
        'openlibrary.org': json({'docs': []}),
      });
      final got = await searchBooks(
        LookupHttp(web.client),
        title: 'Dune',
        author: 'Frank Herbert',
      );
      expect(got.hits.first.title, 'Dune');
      expect(got.hits.first.author, 'Frank Herbert');
    });

    test('a long answer is capped', () async {
      final web = FakeWeb({
        'googleapis.com': json({
          'items': [
            for (var i = 0; i < 15; i++)
              {
                'id': 'v$i',
                'volumeInfo': {'title': 'T$i'},
              },
          ],
        }),
        'openlibrary.org': json(openLibraryDocs),
      });
      final got = await searchBooks(LookupHttp(web.client), title: 'T');
      expect(got.hits, hasLength(maxBookHits));
    });

    test('a Google Books key goes to Google Books alone', () async {
      final web = FakeWeb({
        'googleapis.com': json(googleVolumes),
        'openlibrary.org': json(openLibraryDocs),
      });
      await searchBooks(
        LookupHttp(web.client),
        isbn: '9780306406157',
        googleKey: 'sekret&key',
      );
      expect(web.urls.first.queryParameters['key'], 'sekret&key');
      expect(web.urls.last.queryParameters.containsKey('key'), isFalse);
    });

    test('a series is read from a title or subtitle', () {
      for (final (title, subtitle, name, at) in const [
        (
          "Reaper's Gale (Malazan Book of Fallen 7) (Malazan Book of the Fallen)",
          '',
          'Malazan Book of Fallen',
          7.0,
        ),
        (
          "Reaper's Gale: The Malazan Book of the Fallen 7",
          '',
          'The Malazan Book of the Fallen',
          7.0,
        ),
        (
          "Reaper's Gale",
          'The Malazan Book of the Fallen 7',
          'The Malazan Book of the Fallen',
          7.0,
        ),
        ('Sapiens: A Brief History of Humankind', '', '', 0.0),
        ('Dune', '', '', 0.0),
      ]) {
        expect(deriveSeries(title, subtitle), (name, at), reason: title);
      }
    });

    test('ISBNs are read and refused as the server reads and refuses them', () {
      for (final (given, want) in const [
        ('0306406152', '9780306406157'),
        ('0-306-40615-2', '9780306406157'),
        ('097522980x', '9780975229804'),
        ('978-0-306-40615-7', '9780306406157'),
        ('9791090636071', '9791090636071'),
        ('', ''),
        ('12345', ''),
        ('0306406153', ''),
        ('9780306406158', ''),
        ('978030640615X', ''),
        ('X306406152', ''),
      ]) {
        expect(normalizeIsbn(given), want, reason: given);
      }
      expect(isbnProblem('97803064061577'), contains('and this has 14'));
      expect(isbnProblem('B00X4WHP55'), contains('letters'));
      expect(isbnProblem('0306406153'), contains('does not check out'));
      expect(isbn13to10('9780441172719'), '0441172717');
      expect(isbn13to10('9791090636071'), '');
    });
  });

  group('TMDB', () {
    test('a v3 key is in the address, a v4 token in the header', () async {
      final web = FakeWeb({'themoviedb.org': json(tmdbResults)});
      final http = LookupHttp(web.client);
      final got = await Tmdb(http, 'v3key').search('the matrix', 1999);
      expect(web.urls.single.path, '/3/search/movie');
      expect(web.urls.single.queryParameters, {
        'query': 'the matrix',
        'year': '1999',
        'api_key': 'v3key',
      });
      expect(web.asked.single.headers['Authorization'], isNull);
      expect(got, hasLength(2));
      final m = got.first;
      expect((m.source, m.sourceId, m.mediaType, m.tmdbId), (
        'tmdb',
        '603',
        'movie',
        603,
      ));
      expect((m.title, m.year, m.overview), ('The Matrix', 1999, 'Neo.'));
      expect(m.poster, 'https://image.tmdb.org/t/p/w342/matrix.jpg');

      await Tmdb(http, 'eyFAKE.token').search('x', 0);
      expect(web.asked.last.headers['Authorization'], 'Bearer eyFAKE.token');
      expect(web.urls.last.queryParameters, {'query': 'x'});
    });

    test('a record has the director and the full-size poster', () async {
      final web = FakeWeb({'themoviedb.org': json(tmdbRecord)});
      final d = await Tmdb(LookupHttp(web.client), 'v3key').details(603);
      expect(web.urls.single.path, '/3/movie/603');
      expect(
        web.urls.single.queryParameters['append_to_response'],
        'credits,external_ids',
      );
      expect((d.title, d.year, d.overview), ('The Matrix', 1999, 'Neo.'));
      expect(d.director, 'Lana Wachowski');
      expect(d.poster, 'https://image.tmdb.org/t/p/original/matrix.jpg');
      expect(d.genres, ['Action', 'Science Fiction']);
    });
  });

  group('TheTVDB', () {
    final record = {
      'data': {
        'id': 121361,
        'name': 'Game of Thrones',
        'year': '2011',
        'image': 'https://artworks.thetvdb.com/banners/x.jpg',
        'genres': [
          {'name': 'Drama'},
          {'name': 'Fantasy'},
        ],
        'characters': [
          {
            'name': 'Jon Snow',
            'personName': 'Kit Harington',
            'peopleType': 'Actor',
          },
          {'name': '', 'personName': 'David Benioff', 'peopleType': 'Creator'},
        ],
      },
    };

    test('signs in once, searches and reads a record', () async {
      final web = FakeWeb({
        '/v4/login': json({
          'data': {'token': 'tok123'},
        }),
        '/v4/search': json({
          'data': [
            {
              'tvdb_id': '121361',
              'name': 'Game of Thrones',
              'year': '2011',
              'type': 'series',
              'overview': 'Nine noble families.',
            },
          ],
        }),
        '/v4/series/121361/extended': json(record),
      });
      final tvdb = Tvdb(LookupHttp(web.client), 'k');
      final found = await tvdb.search('Game of Thrones', 2011, show: true);
      expect(web.asked[1].headers['Authorization'], 'Bearer tok123');
      expect(web.urls.elementAt(1).queryParameters['type'], 'series');
      final c = found.single;
      expect((c.source, c.sourceId, c.mediaType, c.title, c.year), (
        'tvdb',
        '121361',
        'show',
        'Game of Thrones',
        2011,
      ));
      final d = await tvdb.details('121361', show: true);
      expect((d.tvdbId, d.title, d.year), (121361, 'Game of Thrones', 2011));
      expect(d.director, 'David Benioff');
      expect(d.genres, hasLength(2));
      expect(d.poster, isNotEmpty);
      expect(web.urls.where((u) => u.path == '/v4/login'), hasLength(1));
    });

    test('the PIN goes with the key only when there is one', () async {
      final web = FakeWeb({
        '/v4/login': json({
          'data': {'token': 'tok'},
        }),
        '/v4/search': json({'data': []}),
      });
      final http = LookupHttp(web.client);
      await Tvdb(http, 'k', pin: '4242').search('Heat', 0);
      expect(jsonDecode(web.asked.first.body), {'apikey': 'k', 'pin': '4242'});
      web.asked.clear();
      await Tvdb(http, 'k').search('Heat', 0);
      expect(jsonDecode(web.asked.first.body), {'apikey': 'k'});
    });

    test('a refused key is said to be one', () async {
      final web = FakeWeb({'/v4/login': status(401)});
      await expectLater(
        Tvdb(LookupHttp(web.client), 'bad').search('x', 0),
        throwsA(
          isA<LookupError>().having(
            (e) => e.failure,
            'failure',
            LookupFailure.auth,
          ),
        ),
      );
    });
  });

  group('games', () {
    const token =
        '{"access_token":"tok123","expires_in":5184000,"token_type":"bearer"}';

    test('IGDB: one token, both headers, the year in UTC', () async {
      final web = FakeWeb({
        'id.twitch.tv': json(token),
        'api.igdb.com': json(
          '[{"id":1029,"name":"Elden Ring","slug":"elden-ring","summary":"A vast world.",'
          '"first_release_date":1645747200,"cover":{"image_id":"co4jni"}}]',
        ),
      });
      final igdb = Igdb(LookupHttp(web.client), 'cid', 'secret');
      final got = await igdb.search('Elden Ring', 0);
      expect(web.asked.first.method, 'POST');
      expect(web.asked.first.body, contains('grant_type=client_credentials'));
      expect(web.asked[1].headers['Client-ID'], 'cid');
      expect(web.asked[1].headers['Authorization'], 'Bearer tok123');
      expect(web.asked[1].body, contains('search "Elden Ring";'));
      final c = got.single;
      expect((c.source, c.sourceId, c.mediaType, c.year), (
        'igdb',
        '1029',
        'game',
        2022,
      ));
      expect(c.poster, endsWith('/co4jni.jpg'));
      await igdb.search('Hades', 0);
      expect(web.urls.where((u) => u.host == 'id.twitch.tv'), hasLength(1));
    });

    Answer wikidata({
      required List<String> hits,
      required Map<String, Object?> claims,
      required Map<String, String> labels,
    }) => (request) {
      final q = request.url.queryParameters;
      if (q['list'] == 'search') {
        return json({
          'query': {
            'search': [
              for (final id in hits)
                {'title': id, 'snippet': 'a <span>video</span> game'},
            ],
          },
        })(request);
      }
      return json({
        'entities': {
          for (final id in q['ids']!.split('|'))
            id: q['props'] == 'claims'
                ? {'claims': claims[id]}
                : {
                    'labels': {
                      'en': {'value': labels[id]},
                    },
                  },
        },
      })(request);
    };

    Map<String, Object?> game(int year) => {
      'P31': [
        {
          'mainsnak': {
            'datavalue': {
              'value': {'id': 'Q7889'},
            },
          },
        },
      ],
      'P577': [
        {
          'mainsnak': {
            'datavalue': {
              'value': {'time': '+$year-01-01T00:00:00Z'},
            },
          },
        },
      ],
    };

    test('Wikidata is held to video games, and to the year asked', () async {
      final web = FakeWeb({
        'wikidata.org': wikidata(
          hits: ['Q_novel', 'Q1', 'Q2'],
          claims: {
            'Q_novel': {
              'P31': [
                {
                  'mainsnak': {
                    'datavalue': {
                      'value': {'id': 'Q47461344'},
                    },
                  },
                },
              ],
            },
            'Q1': game(2010),
            'Q2': game(2023),
          },
          labels: {'Q_novel': 'Alan Wake', 'Q1': 'Alan Wake', 'Q2': 'Alan Wake II'},
        ),
      });
      final wd = WikidataGames(LookupHttp(web.client));
      final got = await wd.search('Alan Wake', 0);
      expect(
        web.urls.first.queryParameters['srsearch'],
        'haswbstatement:P31=Q7889 Alan Wake',
      );
      expect(got.map((h) => h.sourceId), ['Q1', 'Q2']);
      expect((got.first.source, got.first.mediaType), ('wikidata', 'game'));
      expect((await wd.search('Alan Wake', 2023)).single.sourceId, 'Q2');
    });
  });
}
