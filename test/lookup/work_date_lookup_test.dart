// The month and day a phone's own lookups fill beside a work's year (ADR-0158), held to the server's table of what
// each supplier gives (its ADR-0993, internal/metadata/date.go). The suppliers are a fake HTTP client, and it is the
// real store that is checked afterwards: nothing on a screen shows which request said what.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/mirror/abs_mirror.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/lookup/books.dart';
import 'package:tippani/lookup/check.dart';
import 'package:tippani/lookup/doors.dart';
import 'package:tippani/lookup/films.dart';
import 'package:tippani/lookup/games.dart';
import 'package:tippani/lookup/lookup_http.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/wikis.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/screens/metadata_tools_screen.dart' show valueText;
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_abs.dart';
import '../support/fake_metadata.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import 'doors_test.dart' show Covers;
import 'fake_web.dart';

String _volume(String date) =>
    '{"id":"v1","volumeInfo":{"title":"Nausea","authors":["Sartre"],'
    '"publishedDate":"$date"}}';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<SqliteLibraryStore> store() async {
    final s = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
    addTearDown(s.close);
    return s;
  }

  group('each supplier gives as much of the date as it has', () {
    Future<String> google(String date) async => (await googleVolume(
      LookupHttp(FakeWeb({'googleapis.com': json(_volume(date))}).client),
      'v1',
      '',
    )).publishedMd;

    test(
      'Google Books: a day, a month or neither, 1 January as written',
      () async {
        expect(await google('1938-04-14'), '04-14');
        expect(await google('1938-04'), '04');
        expect(await google('1938'), '');
        expect(await google('1938-01-01'), '01-01');
        expect(await google('1938-02-30'), '02', reason: 'no such day');
        expect(await google('1938-13'), '');
      },
    );

    test(
      'TMDB: the release date of a film, the first airing of a show',
      () async {
        final web = FakeWeb({
          '/3/movie/603': json(
            '{"id":603,"title":"The Matrix","release_date":"1999-03-31"}',
          ),
          '/3/tv/1': json(
            '{"id":1,"name":"A show","first_air_date":"2011-04-17"}',
          ),
        });
        final tmdb = Tmdb(LookupHttp(web.client), 'k');
        expect((await tmdb.details(603)).monthDay, '03-31');
        expect((await tmdb.details(1, show: true)).monthDay, '04-17');
      },
    );

    test(
      'TheTVDB: only where the first airing is in the year it gives',
      () async {
        Future<String> aired(String date) async {
          final web = FakeWeb({
            '/v4/login': json({
              'data': {'token': 't'},
            }),
            '/v4/series/1/extended': json({
              'data': {
                'id': 1,
                'name': 'A show',
                'year': '2011',
                'firstAired': date,
              },
            }),
          });
          final got = await Tvdb(
            LookupHttp(web.client),
            'k',
          ).details('1', show: true);
          return got.monthDay;
        }

        expect(await aired('2011-04-17'), '04-17');
        expect(await aired('2010-12-30'), '');
      },
    );

    test('IGDB: to the precision the first release\'s own format states', () async {
      // 25 February 2022, UTC
      Future<String> released(String format) async {
        final web = FakeWeb({
          'id.twitch.tv': json(
            '{"access_token":"t","expires_in":5000,"token_type":"bearer"}',
          ),
          'api.igdb.com': json(
            '[{"id":1,"name":"Elden Ring","first_release_date":1645747200,'
            '"release_dates":[{"date":1645747200,"date_format":{"format":"$format"}},'
            '{"date":1700000000,"date_format":{"format":"YYYYMMMMDD"}}]}]',
          ),
        });
        final got = await Igdb(LookupHttp(web.client), 'c', 's').details('1');
        return got.monthDay;
      }

      expect(await released('YYYYMMMMDD'), '02-25');
      expect(await released('YYYYMMMM'), '02');
      expect(await released('YYYY'), '');
    });

    test(
      'Wikidata: the earliest date of the year, a month only as a month',
      () async {
        Future<String> dated(List<(String, int)> dates) async {
          final web = FakeWeb({
            'wikidata.org': (request) {
              final props = request.url.queryParameters['props'] ?? '';
              return json({
                'entities': {
                  for (final id in request.url.queryParameters['ids']!.split(
                    '|',
                  ))
                    id: props.contains('claims')
                        ? {
                            'labels': {
                              'en': {'value': 'A game'},
                            },
                            'claims': {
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
                                for (final (time, precision) in dates)
                                  {
                                    'mainsnak': {
                                      'datavalue': {
                                        'value': {
                                          'time': time,
                                          'precision': precision,
                                        },
                                      },
                                    },
                                  },
                              ],
                            },
                          }
                        : {
                            'labels': {
                              'en': {'value': 'A game'},
                            },
                          },
                },
              })(request);
            },
          });
          final got = await WikidataGames(LookupHttp(web.client)).details('Q1');
          return got!.monthDay;
        }

        expect(await dated([('+2010-05-14T00:00:00Z', 11)]), '05-14');
        expect(await dated([('+2010-05-00T00:00:00Z', 10)]), '05');
        expect(await dated([('+2010-01-01T00:00:00Z', 9)]), '');
        expect(
          await dated([
            ('+2010-05-00T00:00:00Z', 10),
            ('+2010-05-14T00:00:00Z', 11),
          ]),
          '05-14',
          reason: 'a day beats the month it is in',
        );
      },
    );

    test('Letterboxd: the date it was made, to the day it states', () async {
      final web = FakeWeb({
        'letterboxd.com': json(
          '<script type="application/ld+json">{"name":"Parasite",'
          '"dateCreated":"2019-05-30"}</script>',
        ),
      });
      final got = await letterboxdDetails(LookupHttp(web.client), 'parasite');
      expect((got!.year, got.monthDay), (2019, '05-30'));
    });

    test(
      'two answers about one book: the earliest year brings its own date',
      () async {
        final web = FakeWeb({
          'googleapis.com': json(
            '{"items":[${_volume('1959-06-01')},${_volume('1938-04')}]}',
          ),
          'openlibrary.org': json('{"docs":[]}'),
        });
        final got = await searchBooks(LookupHttp(web.client), title: 'Nausea');
        expect(
          {for (final h in got.hits) (h.publishedYear, h.publishedMd)},
          {(1938, '04')},
        );
      },
    );
  });

  test('Audiobookshelf\'s published date comes in with a new work, where it '
      'agrees with its published year', () async {
    for (final (date, want) in const [
      ('2015-09-04', '09-04'),
      ('2014-09-04', ''),
    ]) {
      final server = FakeAbs();
      ((server.book['media']! as Map)['metadata']! as Map)['publishedDate'] =
          date;
      final client = (await connectedAbs(server)).account.client()!;
      final lib = await store();
      await AbsMirror(
        library: lib,
        editions: MemoryEditionStore(),
        pageSize: 2,
      ).run(client, ['lib-1']);
      final w = (await lib.works()).single;
      expect((w.year, w.monthDay, w.monthDayMine), (2015, want, false));
    }
  });

  group('a check of a work of the phone\'s own', () {
    late SqliteLibraryStore lib;

    /// The work checked against a Google Books record published on [date].
    Future<(FallbackMetadataService, ReverifyItem)> check(
      Work w,
      String date,
    ) async {
      final web = FakeWeb({'googleapis.com': json(_volume(date))});
      final checks = PhoneChecks(
        PhoneLookups(FakeKeys(), client: web.client),
        lib,
        Covers(),
      );
      final meta = FallbackMetadataService(FakeMetadata(), checks);
      final items = await meta.check([
        GapWork(kind: 'book', id: w.id, title: w.title, local: true),
      ], offers: true);
      return (meta, items.single);
    }

    Future<Work> book({
      int year = 1938,
      String md = '',
      bool mine = false,
    }) async {
      lib = await store();
      final w = await lib.addWork(
        WorkDraft(
          title: 'Nausea',
          kind: WorkKind.book,
          creator: 'Sartre',
          year: year,
          monthDay: md,
          monthDayMine: mine,
        ),
      );
      await lib.setWorkDetails(
        w.id,
        const WorkDetails(lookupIds: {'google': 'v1'}),
      );
      return (await lib.work(w.id))!;
    }

    FieldDiff? date(ReverifyItem item) =>
        item.diffs.where((d) => d.field == 'published_md').firstOrNull;

    Future<ApplyResult> take(
      FallbackMetadataService meta,
      ReverifyItem item,
      Set<String> fields,
    ) async {
      final picked = [
        for (final d in item.diffs)
          if (fields.contains(d.field)) d,
      ];
      final said = await meta.apply([
        ApplyItem(
          type: 'book',
          id: item.id,
          set: {for (final d in picked) d.field: d.fresh},
          expect: {for (final d in picked) d.field: d.stored},
        ),
      ]);
      return said.single;
    }

    test('offers the whole date in words and writes it when ticked', () async {
      final w = await book();
      final (meta, item) = await check(w, '1938-04-14');
      expect(
        valueText(date(item)!.fresh, field: 'published_md'),
        '14 April 1938',
      );
      expect(date(item)!.yours, isFalse);
      expect((await take(meta, item, {'published_md'})).ok, isTrue);
      final now = (await lib.work(w.id))!;
      expect(
        (now.year, now.monthDay, now.monthDayMine),
        (1938, '04-14', false),
      );
    });

    test('says nothing where the work has one for that year', () async {
      final w = await book(md: '02');
      final (_, item) = await check(w, '1938-04-14');
      expect(date(item), isNull);
    });

    test(
      'marks one the reader decided, and writes it only when ticked',
      () async {
        final w = await book(mine: true);
        final (meta, item) = await check(w, '1938-04-14');
        expect(date(item)!.yours, isTrue);
        expect((await take(meta, item, {'published_md'})).ok, isTrue);
        final now = (await lib.work(w.id))!;
        expect((now.monthDay, now.monthDayMine), ('04-14', false));
      },
    );

    test(
      'a date of another year is not written beside the year kept',
      () async {
        final w = await book(year: 1959);
        final (meta, item) = await check(w, '1938-04-14');
        final said = await take(meta, item, {'published_md'});
        expect(said.note, contains('month and day left'));
        final now = (await lib.work(w.id))!;
        expect((now.year, now.monthDay), (1959, ''));
      },
    );

    test('takes year and date together when both are ticked', () async {
      final w = await book(year: 1959, md: '02-02');
      final (meta, item) = await check(w, '1938-04-14');
      expect(
        (await take(meta, item, {'published_year', 'published_md'})).ok,
        isTrue,
      );
      final now = (await lib.work(w.id))!;
      expect((now.year, now.monthDay), (1938, '04-14'));
    });
  });

  group('linking a film on the phone', () {
    late SqliteLibraryStore lib;

    Future<Work> link(Work w) async {
      final web = FakeWeb({
        '/3/search/movie': json(
          '{"results":[{"id":603,"title":"The Matrix","release_date":"1999-03-31"}]}',
        ),
        '/3/movie/603': json(
          '{"id":603,"title":"The Matrix","release_date":"1999-03-31"}',
        ),
      });
      final checks = PhoneChecks(
        PhoneLookups(
          FakeKeys({SupplierField.tmdbKey: 'k'}),
          client: web.client,
        ),
        lib,
        Covers(),
      );
      SharedPreferences.setMockInitialValues({});
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: FakeServer().factory,
      );
      await c.load();
      final edit = FallbackWorkEdit(PairedWorkEdit(c), checks);
      await edit.linkSource(w, (await edit.findSources(w)).first);
      return (await lib.work(w.id))!;
    }

    Future<Work> film({int? year, String md = '', bool mine = false}) async {
      lib = await store();
      return lib.addWork(
        WorkDraft(
          title: 'The Matrix',
          kind: WorkKind.film,
          year: year,
          monthDay: md,
          monthDayMine: mine,
        ),
      );
    }

    test('fills the date of a work that has none', () async {
      final got = await link(await film());
      expect(
        (got.year, got.monthDay, got.monthDayMine),
        (1999, '03-31', false),
      );
    });

    test('keeps one already there in that year', () async {
      final got = await link(await film(year: 1999, md: '04'));
      expect((got.year, got.monthDay), (1999, '04'));
    });

    test('does not put back one the reader cleared', () async {
      final got = await link(await film(year: 1999, mine: true));
      expect((got.year, got.monthDay, got.monthDayMine), (1999, '', true));
    });
  });
}
