// Casts the phone reads for itself: what each source lists, how a list is added to the one held, and how it reaches
// the server without doubling or losing anything (ADR-0157). It knows the doors' own calls and the fake suppliers'
// addresses, since which side was asked and what was sent are what is being held.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/casts.dart';
import 'package:tippani/lookup/check.dart';
import 'package:tippani/lookup/doors.dart';
import 'package:tippani/lookup/lookup_http.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/push_sync.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, controller, phone;
import 'fake_web.dart';

const tvdbRecord = {
  'data': {
    'name': 'The Third Man',
    'year': '1949',
    'characters': [
      {
        'name': 'Harry Lime',
        'personName': 'Orson Welles',
        'peopleId': 7,
        'peopleType': 'Actor',
        'personImgURL': 'https://artworks.thetvdb.com/welles.jpg',
        'image': 'https://artworks.thetvdb.com/lime.jpg',
      },
      {'name': '', 'personName': 'Carol Reed', 'peopleType': 'Director'},
    ],
  },
};

FakeWeb tvdb() => FakeWeb({
  '/v4/login': json({
    'data': {'token': 't'},
  }),
  '/v4/movies/42/extended': json(tvdbRecord),
  'artworks.thetvdb.com': picture(),
});

void main() {
  test('TMDB lists a film\'s actors, and a show\'s first part each', () {
    final film = tmdbCast({
      'credits': {
        'cast': [
          {
            'id': 1,
            'name': 'Celia Johnson',
            'character': 'Laura Jesson',
            'profile_path': '/c.jpg',
          },
        ],
      },
    }, show: false);
    expect(film.single.toJson(), {
      'character': 'Laura Jesson',
      'actor': 'Celia Johnson',
      'person_id': '1',
      'image_url': 'https://image.tmdb.org/t/p/original/c.jpg',
    });
    final show = tmdbCast({
      'aggregate_credits': {
        'cast': [
          {
            'id': 2,
            'name': 'Sam',
            'roles': [
              {'character': 'First'},
              {'character': 'Second'},
            ],
          },
        ],
      },
    }, show: true);
    expect(show.single.character, 'First');
  });

  test('a list is only ever added to', () {
    const held = [
      CastMember(id: 3, character: 'Harry Lime', actor: 'Orson Welles'),
      CastMember(character: 'Typed by hand', actor: ''),
    ];
    final got = addCast(held, const [
      FoundCast(
        character: 'harry  lime',
        actor: 'ORSON WELLES',
        image: 'https://image.tmdb.org/t/p/original/w.jpg',
      ),
      FoundCast(character: 'Anna', actor: 'Alida Valli'),
      FoundCast(character: 'Anna', actor: 'Alida Valli'),
    ]);
    expect(
      [for (final c in got) c.character],
      ['Harry Lime', 'Typed by hand', 'Anna'],
    );
    expect(got.first.id, 3);
    expect(got.first.actorImageUrl, isNotEmpty);
  });

  test('a game\'s voices come from Wikidata, by the IGDB short name', () async {
    final web = FakeWeb({
      'list=search': json({
        'query': {
          'search': [
            {'title': 'Q1'},
          ],
        },
      }),
      'ids=Q1&': json({
        'entities': {
          'Q1': {
            'claims': {
              'P725': [
                {
                  'mainsnak': {
                    'datavalue': {
                      'value': {'id': 'Q2'},
                    },
                  },
                  'qualifiers': {
                    'P4633': [
                      {
                        'datavalue': {'value': 'Geralt'},
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      }),
      'ids=Q2&': json({
        'entities': {
          'Q2': {
            'labels': {
              'en': {'value': 'Doug Cockle'},
            },
            'claims': {
              'P18': [
                {
                  'mainsnak': {
                    'datavalue': {'value': 'Doug Cockle.jpg'},
                  },
                },
              ],
            },
          },
        },
      }),
    });
    final got = await gameVoiceCast(LookupHttp(web.client), 'the-witcher-3');
    expect(got.single.character, 'Geralt');
    expect(got.single.actor, 'Doug Cockle');
    expect(got.single.image, contains('Special:FilePath/Doug%20Cockle.jpg'));
    expect(
      web.urls.first.queryParameters['srsearch'],
      'haswbstatement:P5794=the-witcher-3',
    );
  });

  test('an IMDb page is read from the id in whatever was pasted', () async {
    expect(
      imdbTitleId('https://www.imdb.com/title/tt0041959/?ref=x'),
      'tt0041959',
    );
    expect(imdbTitleId('the third man'), '');
    final data = jsonEncode({
      'props': {
        'pageProps': {
          'mainColumnData': {
            'cast': {
              'edges': [
                {
                  'node': {
                    'name': {
                      'id': 'nm1',
                      'nameText': {'text': 'Orson Welles'},
                    },
                    'characters': [
                      {'name': 'Harry Lime'},
                    ],
                  },
                },
              ],
            },
          },
        },
      },
    });
    final web = FakeWeb({
      'tt0041959': json(
        '<script id="__NEXT_DATA__" type="application/json">$data</script>',
      ),
      'tt0000001': status(404),
    });
    final got = await imdbCast(LookupHttp(web.client), 'tt0041959');
    expect(got!.single.actor, 'Orson Welles');
    expect(await imdbCast(LookupHttp(web.client), 'tt0000001'), isNull);
  });

  group('asking for a film\'s cast', () {
    late MemoryLibrary lib;
    late Covers covers;
    late AppController c;
    late OfflineWrites writes;
    late FakeServer server;

    Future<Work> film({int? serverId, bool paired = true}) async {
      server = FakeServer();
      c = await controller(server, paired: paired);
      writes = OfflineWrites(
        c,
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
      );
      lib = MemoryLibrary();
      covers = Covers();
      final w = await lib.addWork(
        const WorkDraft(title: 'The Third Man', kind: WorkKind.film),
      );
      await lib.setWorkDetails(
        w.id,
        const WorkDetails(lookupIds: {'tvdb': '42'}),
      );
      if (serverId != null) await lib.setWorkServerId(w.id, serverId);
      return (await lib.work(w.id))!;
    }

    FallbackWorkEdit edit(FakeWeb web) => FallbackWorkEdit(
      PairedWorkEdit(c, writes: writes),
      PhoneChecks(phone(web, {SupplierField.tvdbKey: 'k'}), lib, covers),
      writes: writes,
    );

    test('with no server the phone reads it and keeps the pictures', () async {
      final w = await film(paired: false);
      final door = edit(tvdb());
      await door.fetchCastFromTvdb(w);
      expect(door.foundByPhone, isTrue);
      final cast = (await lib.work(w.id))!.details.cast;
      expect(cast.single.character, 'Harry Lime');
      expect(covers.kept[cast.single.actorImage], isNotNull);
      expect(covers.kept[cast.single.characterImage], isNotNull);
      expect(writes.pending.value, 0);
    });

    test('a server that answers is not second-guessed', () async {
      final w = await film(serverId: 9);
      server.extra = (r, path) async =>
          path.endsWith('/cast/tvdb') ? server.json({'cast': []}) : null;
      final web = tvdb();
      await edit(web).fetchCastFromTvdb(w);
      expect(web.asked, isEmpty);
    });

    test('out of reach, the list waits for the server, once', () async {
      final w = await film(serverId: 9);
      server.unreachable = true;
      final door = edit(tvdb());
      await door.fetchCastFromTvdb(w);
      expect(writes.pending.value, 1);
      expect(castIsWaiting(writes, 9), isTrue);
      expect(castIsWaiting(writes, 10), isFalse);

      final sent = <Object?>[];
      server
        ..unreachable = false
        ..extra = (r, path) async {
          if (!path.endsWith('/metadata/reverify/apply')) return null;
          sent.add(jsonDecode(r.body));
          return server.json({
            'results': [
              {'ok': true},
            ],
          });
        };
      await writes.flush();
      await writes.flush();
      expect(sent, hasLength(1));
      final item = ((sent.single as Map)['items'] as List).single as Map;
      expect((item['type'], item['id']), ('movie', 9));
      expect(item.containsKey('expect'), isFalse);
      final row = ((item['set'] as Map)['cast'] as List).single as Map;
      expect(row['character'], 'Harry Lime');
      expect(row['character_image_url'], contains('lime.jpg'));
    });

    test('the server\'s list keeps the pictures it has not fetched', () async {
      final w = await film(serverId: 9);
      await lib.setWorkDetails(
        w.id,
        const WorkDetails(
          cast: [
            CastMember(
              character: 'Harry Lime',
              actor: 'Orson Welles',
              actorImage: 'kept0.jpg',
              actorImageUrl: 'https://artworks.thetvdb.com/welles.jpg',
            ),
          ],
        ),
      );
      server.extra = (r, path) async => path.endsWith('/movies/9')
          ? server.json({'id': 9, 'title': 'The Third Man'})
          : path.endsWith('/movies/9/cast')
          ? server.json({
              'cast': [
                {'id': 1, 'character': 'Harry Lime', 'actor': 'Orson Welles'},
              ],
            })
          : null;
      final held = (await lib.work(w.id))!;
      final got = await PairedWorkDetails(c).fetch(held);
      expect(got!.cast.single.id, 1);
      expect(got.cast.single.actorImage, 'kept0.jpg');
      // while a list of the phone's is still on its way the server's is not the whole one
      final waiting = await PairedWorkDetails(
        c,
        castWaiting: (_) => true,
      ).fetch(held);
      expect(waiting!.cast.single.id, 0);
    });
  });

  test(
    'an empty list of the server\'s does not wipe what the phone found',
    () async {
      final server = FakeServer();
      final c = await controller(server);
      final lib = MemoryLibrary();
      final w = await lib.addWork(
        const WorkDraft(title: 'The Third Man', kind: WorkKind.film),
      );
      await lib.setWorkDetails(
        w.id,
        const WorkDetails(
          cast: [
            CastMember(
              character: 'Harry Lime',
              actor: 'Orson Welles',
              actorImageUrl: 'https://artworks.thetvdb.com/welles.jpg',
            ),
          ],
        ),
      );
      await lib.setWorkServerId(w.id, 9);
      server.extra = (r, path) async => path.endsWith('/movies/9')
          ? server.json({'id': 9, 'title': 'The Third Man'})
          : path.endsWith('/movies/9/cast')
          ? server.json({'cast': []})
          : null;
      final told = <int?>[];
      final got = await PairedWorkDetails(
        c,
        castOnlyHere: (work) async => told.add(work.serverId),
      ).fetch((await lib.work(w.id))!);
      expect(got!.cast.single.actor, 'Orson Welles');
      expect(told, [9]);
    },
  );

  test('a work sent for the first time is reported, for its cast', () async {
    final server = FakeServer();
    final c = await controller(server);
    final lib = MemoryLibrary();
    await lib.addWork(
      const WorkDraft(title: 'The Third Man', kind: WorkKind.film),
    );
    final told = <(String, int)>[];
    final push = PushSync(lib, c)
      ..created = (w, id) async => told.add((w.title, id));
    await push.push(serverTwins: false);
    await push.push(serverTwins: false);
    expect(told, hasLength(1));
    expect(told.single.$1, 'The Third Man');
  });
}
