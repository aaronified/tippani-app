// A TMDB key travels in the address and cookies and keys in headers, so nothing that could hold one may come back out:
// not in a message the reader sees, not in an error's own words, not on the console. It knows the keys store and the
// lookups' own calls, since what is held is what does NOT appear.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tippani/api/server_call.dart';
import 'package:tippani/lookup/lookup_http.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/pictures.dart';
import 'package:tippani/metadata/supplier_keys.dart';

import 'fake_web.dart';

const secrets = {
  SupplierField.tmdbKey: 'SECRET-tmdb',
  SupplierField.tvdbKey: 'SECRET-tvdb',
  SupplierField.tvdbPin: 'SECRET-pin',
  SupplierField.igdbClientId: 'SECRET-id',
  SupplierField.igdbSecret: 'SECRET-igdb',
  SupplierField.googleBooksKey: 'SECRET-books',
  SupplierField.amazonCookie: 'session-id=SECRET-cookie',
  SupplierField.googleScrape: 'true',
};

/// A failure that quotes everything it was given, as a careless library might.
Never _blurt(http.Request r) =>
    throw http.ClientException('${r.url} ${r.headers} ${r.body}', r.url);

http.Response _echo(http.Request r, int code) =>
    http.Response('${r.url} ${r.headers} ${r.body}', code);

void main() {
  /// Every lookup there is, run against [answer]; what each one threw or said.
  Future<String> run(Answer answer) async {
    final said = <Object>[];
    final printed = <String>[];
    await runZoned(
      () async {
        final web = FakeWeb({'': answer});
        final phone = PhoneLookups(
          FakeKeys(secrets),
          client: web.client,
          timeout: const Duration(milliseconds: 50),
        );
        Future<void> one(Future<Object?> Function() ask) async {
          try {
            said.add('${await ask()}');
          } on ServerException catch (e) {
            said.addAll([e.message, e.detail, '$e']);
          } on Object catch (e) {
            said.add('$e');
          }
        }

        await one(() => phone.books(title: 'Dune'));
        await one(() => phone.books(isbn: '9780306406157'));
        await one(() => phone.films('Heat'));
        await one(() => phone.games('Hades'));
        for (final source in const ['tmdb', 'tvdb', 'igdb', 'wikidata']) {
          await one(
            () => phone.record(source, source == 'wikidata' ? 'Q1' : '1'),
          );
        }
        await one(
          () => amazonImageSearch(
            phone.web,
            'Dune',
            cookie: secrets[SupplierField.amazonCookie]!,
            domain: '',
          ),
        );
        await one(() => googleImageScrape(phone.web, 'Dune', enabled: true));
        await one(
          () => fetchCatalogueImage(phone.web, 'https://image.tmdb.org/x'),
        );
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => printed.add(line),
      ),
    );
    return '${said.join('\n')}\n${printed.join('\n')}';
  }

  for (final (how, answer) in <(String, Answer)>[
    ('a network failure that quotes the request', _blurt),
    ('an error page that echoes the request', (r) => _echo(r, 500)),
    ('a refusal that echoes the request', (r) => _echo(r, 401)),
    ('a page that is not the answer asked for', (r) => _echo(r, 200)),
  ]) {
    test('$how lets no key out', () async {
      expect(await run(answer), isNot(contains('SECRET')));
    });
  }

  test('a key does not follow a redirect to another host', () async {
    final web = FakeWeb({
      'www.amazon.com': (_) => http.Response(
        '',
        302,
        headers: {'location': 'https://elsewhere.example/take'},
      ),
      'elsewhere.example': status(200),
    });
    await amazonImageSearch(
      LookupHttp(web.client),
      'Dune',
      cookie: secrets[SupplierField.amazonCookie]!,
      domain: '',
    );
    final there = web.asked.where((r) => r.url.host == 'elsewhere.example');
    expect(there, isNotEmpty);
    for (final r in there) {
      expect(
        r.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('cookie')),
      );
    }
  });

  test('requests carry nothing about the reader or the server', () async {
    final web = FakeWeb({
      'googleapis.com': json(googleVolumes),
      'openlibrary.org': json(openLibraryDocs),
    });
    await PhoneLookups(FakeKeys(), client: web.client).books(title: 'Dune');
    for (final r in web.asked) {
      expect(r.headers, {'User-Agent': 'Tippani/1.0'});
      expect('${r.url}', isNot(contains('q.example.org')));
    }
  });
}
