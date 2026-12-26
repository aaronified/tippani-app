// The suppliers that answer with a page and not a database, and the picture rules, held to the server's own tests
// (tippani, internal/metadata: letterboxd, google_scrape, image_search, wiki_lookup, fandom_links). It knows the
// pages' markup and the suppliers' addresses, which is the whole of what is being held.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tippani/lookup/lookup_http.dart';
import 'package:tippani/lookup/pictures.dart';
import 'package:tippani/lookup/wikis.dart';

import 'fake_web.dart';

const _letterboxdPage = '''<html><head>
<script type="application/ld+json">
/* <![CDATA[ */
{"@type":"Movie","name":"V for Vendetta",
 "description":"In a world in which Great Britain has become a fascist state...",
 "image":"https://a.ltrbxd.com/resized/film-poster/51400-v-for-vendetta.jpg",
 "genre":["Thriller","Science Fiction"],
 "director":[{"@type":"Person","name":"Lana Wachowski"},{"@type":"Person","name":"Lilly Wachowski"}],
 "dateCreated":"2005-12-11",
 "productionCompany":[{"@type":"Organization","name":"Virtual Studios"},{"@type":"Organization","name":"Anarchos"}]}
/* ]]> */
</script></head><body><a href="/films/year/2005/">2005</a></body></html>''';

Answer _page(String body, [int status = 200]) =>
    (_) => http.Response(body, status, headers: {'content-type': 'text/html'});

void main() {
  group('Letterboxd', () {
    test('the slug keeps a leading article', () {
      expect(letterboxdSlug('V for Vendetta'), 'v-for-vendetta');
      expect(letterboxdSlug('The Matrix'), 'the-matrix');
      expect(letterboxdSlug('Star Wars: A New Hope'), 'star-wars-a-new-hope');
      expect(letterboxdSlug('WALL·E'), 'wall-e');
      expect(letterboxdSlug('8½'), '8');
      expect(letterboxdSlug('  Heat  '), 'heat');
      expect(letterboxdSlug(''), '');
    });

    test('reads the published record, and a missed guess is silence', () async {
      final web = FakeWeb({
        '/film/v-for-vendetta/': _page(_letterboxdPage),
        'letterboxd.com': status(404),
      });
      final d = (await letterboxdDetails(
        LookupHttp(web.client),
        'V for Vendetta',
      ))!;
      expect(d.title, 'V for Vendetta');
      expect(d.director, 'Lana Wachowski, Lilly Wachowski');
      expect(d.publisher, 'Virtual Studios');
      expect(d.year, 2005);
      expect(d.overview, startsWith('In a world'));
      expect((d.source, d.sourceId), ('letterboxd', 'v-for-vendetta'));
      expect(
        await letterboxdDetails(LookupHttp(web.client), 'Not There'),
        isNull,
      );
    });

    test(
      'the page\'s year stands in, and a page with no record is refused',
      () {
        final d = parseLetterboxd(
          '<html><script type="application/ld+json">{"@type":"Movie","name":"Heat",'
              '"description":"x"}</script><a href="/films/year/1995/">1995</a></html>',
          'heat',
        )!;
        expect((d.title, d.year), ('Heat', 1995));
        expect(
          () => parseLetterboxd('<html>nothing here</html>', 'x'),
          throwsA(isA<LookupError>()),
        );
      },
    );
  });

  group('wikis', () {
    test('an article is the work only when it is that work', () {
      for (final (article, work, medium, year, want) in const [
        ('The Matrix (1999 film)', 'The Matrix', 'movie', 1999, true),
        ('The Matrix', 'The Matrix', 'movie', 1999, true),
        ('The Matrix (franchise)', 'The Matrix', 'movie', 1999, false),
        ('The Matrix Reloaded', 'The Matrix', 'movie', 1999, false),
        ('The Matrix (1960 film)', 'The Matrix', 'movie', 1999, false),
        ('Matrix (film)', 'The Matrix', 'movie', 0, false),
        ('Tetris (video game)', 'Tetris', 'game', 1984, true),
        ('Tetris (video game)', 'Tetris', 'movie', 1984, false),
        ('Dune (2021 film)', 'Dune', 'movie', 0, true),
        ('Dune (novel)', 'Dune', 'movie', 0, false),
        ('Fargo (TV series)', 'Fargo', 'show', 2014, true),
        ('', 'Fargo', 'show', 2014, false),
      ]) {
        expect(
          wikipediaWorkFits(article, work, medium, year),
          want,
          reason: '$article for $work ($medium $year)',
        );
      }
    });

    test('a long introduction is cut at 2000 characters', () async {
      final web = FakeWeb({
        'en.wikipedia.org': json({
          'query': {
            'pages': [
              {'title': 'Dune (2021 film)', 'index': 1, 'extract': 'é' * 2500},
            ],
          },
        }),
      });
      final d = (await wikipediaWorkDetails(
        LookupHttp(web.client),
        'Dune',
        'movie',
        2021,
      ))!;
      expect(web.urls.single.queryParameters['gsrsearch'], 'Dune film');
      expect(d.title, 'Dune');
      expect(d.overview.runes.length, 2000);
      expect(d.overview, endsWith('…'));
    });

    test('a wiki is guessed from the title, then the series', () {
      expect(
        fandomCandidates('Memories of Ice', 'Malazan Book of the Fallen'),
        contains('malazan'),
      );
      expect(
        fandomCandidates('Blood of Elves', 'The Witcher Saga'),
        contains('witcher'),
      );
      expect(fandomCandidates('Memories of Ice').first, 'memoriesofice');
      final long = fandomCandidates(
        'Some Very Long Instalment Title: With A Subtitle',
        'An Extremely Long Running Series Of Many Separate Words Indeed',
      );
      expect(long.length, lessThanOrEqualTo(8));
      expect(long, contains('extremely'));
    });

    test('only a Fandom wiki comes out of the search', () async {
      Future<String> found(String url) => fandomFindWiki(
        LookupHttp(
          FakeWeb({
            'community.fandom.com': json({
              'items': [
                {'url': url},
              ],
            }),
            'fandom.com': status(404),
          }).client,
        ),
        'Itkovian',
      );
      expect(
        await found('https://malazan.fandom.com/wiki/Itkovian'),
        'malazan',
      );
      expect(await found('https://community.fandom.com/wiki/X'), '');
      expect(await found('https://evil.example/wiki/Thing'), '');
      expect(await found('https://fandom.com.evil.example/x'), '');
      expect(await found('https://a.b.fandom.com/x'), '');
    });

    test('a stored wiki that is not a label is never asked', () async {
      final web = FakeWeb({});
      for (final wiki in ['a.evil.com', 'x/../y', '', 'a b', '-x']) {
        expect(
          await fandomWorkDetails(LookupHttp(web.client), 'Geralt', wiki),
          isNull,
        );
      }
      expect(web.asked, isEmpty);
    });
  });

  group('pictures', () {
    test('Amazon\'s sizes of one picture are one candidate', () async {
      final web = FakeWeb({
        'www.amazon.com': _page(
          '<img src="https://m.media-amazon.com/images/I/aaa._AC_SX466_.jpg">'
          '<img src="https://m.media-amazon.com/images/I/aaa._SY300_.jpg">'
          '<img src="https://m.media-amazon.com/images/I/bbb.jpg">'
          '<img src="https://images-na.ssl-images-amazon.com/images/G/sprite.png">',
        ),
      });
      final hits = await amazonImageSearch(
        LookupHttp(web.client),
        'Heat blu-ray',
        cookie: 'session=1',
      );
      expect(web.asked.single.headers['Cookie'], 'session=1');
      expect(
        [for (final h in hits) h.url],
        [
          'https://m.media-amazon.com/images/I/aaa.jpg',
          'https://m.media-amazon.com/images/I/bbb.jpg',
        ],
      );
    });

    test(
      'with no cookie Amazon is not asked, and a refusal is silence',
      () async {
        final web = FakeWeb({'www.amazon.com': status(503)});
        final door = LookupHttp(web.client);
        expect(await amazonImageSearch(door, 'Heat', cookie: ''), isEmpty);
        expect(web.asked, isEmpty);
        expect(await amazonImageSearch(door, 'Heat', cookie: 's=1'), isEmpty);
      },
    );

    test('the cookie goes to an Amazon host only', () {
      expect(amazonHost(''), 'www.amazon.com');
      expect(amazonHost('www.amazon.co.uk'), 'www.amazon.co.uk');
      expect(amazonHost('www.amazon.com.evil.example'), 'www.amazon.com');
      expect(amazonHost('evil.example/www.amazon.com'), 'www.amazon.com');
    });

    test(
      'Google is asked only when switched on, and its previews read',
      () async {
        final web = FakeWeb({
          'google.com': _page(
            '<img src="https://encrypted-tbn0.gstatic.com/images?q=tbn:ABC&amp;s">',
          ),
        });
        final door = LookupHttp(web.client);
        expect(await googleImageScrape(door, 'Heat', enabled: false), isEmpty);
        expect(web.asked, isEmpty);
        final got = await googleImageScrape(door, 'Heat', enabled: true);
        expect(web.asked.single.headers['Cookie'], contains('CONSENT='));
        expect(
          got.single.url,
          'https://encrypted-tbn0.gstatic.com/images?q=tbn:ABC&s',
        );
        expect(got.single.thumb, got.single.url);
      },
    );

    test('a placeholder, a page and a 404 are not covers', () async {
      Answer head(int status, String type, int length) =>
          (_) => http.Response(
            '',
            status,
            headers: {'content-type': type, 'content-length': '$length'},
          );
      final door = LookupHttp(
        FakeWeb({
          'real.jpg': head(200, 'image/jpeg', 40000),
          'placeholder.gif': head(200, 'image/gif', 43),
          'notimage': head(200, 'text/html', 4000),
          'missing.jpg': head(404, 'image/jpeg', 4000),
        }).client,
      );
      expect(await imageIsReal(door, 'https://x.example/real.jpg'), isTrue);
      for (final no in ['placeholder.gif', 'notimage', 'missing.jpg']) {
        expect(await imageIsReal(door, 'https://x.example/$no'), isFalse);
      }
    });

    test('a catalogue picture comes from a picture host, and is one', () async {
      final web = FakeWeb({
        'books.google.com/redirect': (_) => http.Response(
          '',
          302,
          headers: {'location': 'https://evil.example/a.jpg'},
        ),
        'books.google.com/page': _page('<html>' * 200),
        'books.google.com/big': picture(LookupHttp.maxImage + 1),
        'books.google.com/ok': picture(),
      });
      final door = LookupHttp(web.client);
      Future<Object?> fetch(String url) => fetchCatalogueImage(door, url);
      expect(await fetch('https://books.google.com/ok'), isNotNull);
      expect(await fetch('https://books.google.com/redirect'), isNull);
      expect(await fetch('https://books.google.com/page'), isNull);
      expect(await fetch('https://books.google.com/big'), isNull);
      expect(await fetch('http://books.google.com/ok'), isNull);
      expect(await fetch('https://evil.example/a.jpg'), isNull);
      expect(web.urls.any((u) => u.host == 'evil.example'), isFalse);
    });

    test('a width is read from a JPEG, PNG and GIF', () {
      Uint8List b(List<int> x) => Uint8List.fromList(x);
      expect(
        imageWidth(
          b([
            0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
            0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 2, 88, 0, 0, 3, 132,
          ]),
        ),
        600,
      );
      expect(imageWidth(b([...'GIF89a'.codeUnits, 0x58, 0x02, 1, 0])), 600);
      expect(
        imageWidth(
          b([0xFF, 0xD8, 0xFF, 0xC0, 0, 17, 8, 3, 132, 2, 88, 0, 0, 0]),
        ),
        600,
      );
      expect(imageWidth(b([1, 2, 3])), 0);
    });
  });
}
