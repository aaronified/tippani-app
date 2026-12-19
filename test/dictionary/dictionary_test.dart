import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/dictionary/dictionary_service.dart';
import 'package:tippani/dictionary/lookup_sheet.dart';
import 'package:tippani/dictionary/pack.dart';
import 'package:tippani/dictionary/pack_downloads.dart';
import 'package:tippani/dictionary/quote_lookup.dart';
import 'package:tippani/dictionary/saved_words.dart';
import 'package:tippani/dictionary/wiki_lookup.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/saved_words_screen.dart';

// A word in a book means something: the reader selects it, presses Define and the sheet says what it means; a word inside the
// meaning can be followed and Back returns; a star keeps the word with its meaning, and the kept words read with no network.
// Another language downloads once and then works offline. Declared exception: the test writes a dictionary pack in the
// published pack format (manifest, gzip entry shard, gzip index) because that format is what a download hands the app.

Map<String, Map<String, List<int>>> _pack(
  String lang,
  List<Map<String, Object?>> entries,
) {
  final lines = [for (final e in entries) jsonEncode(e)].join('\n');
  final shard = gzip.encode(utf8.encode(lines));
  final index = gzip.encode(
    utf8.encode(
      [
        for (var i = 0; i < entries.length; i++)
          '${(entries[i]['h'] as String).toLowerCase()}\t$i\t',
      ].join('\n'),
    ),
  );
  final manifest = utf8.encode(
    jsonEncode({
      'format': 1,
      'language': lang,
      'name': lang,
      'sources': {
        'w': {'page_url': 'https://$lang.wiktionary.org/wiki/{title}'},
      },
      'entries': [
        {'f': 'e0000.jsonl.gz', 'n': 0, 'count': entries.length},
      ],
      'index': [
        {'f': 'i0000.tsv.gz', 'first': ''},
      ],
    }),
  );
  return {
    '': {
      'manifest.json': manifest,
      'e0000.jsonl.gz': shard,
      'i0000.tsv.gz': index,
    },
  };
}

final _english = [
  {
    'h': 'harbour',
    'p': 'noun',
    'ipa': 'ˈhɑːbə',
    's': [
      {
        'g': 'boat',
        'ex': [
          {'t': 'The harbour was quiet.'},
        ],
      },
    ],
  },
  {
    'h': 'Arbour',
    'p': 'propn',
    'ety':
        '* As an English surname, from the noun arbour. * As a French '
        'surname, variant of Harbour.',
    's': [
      {'g': 'A surname.'},
    ],
  },
  {
    'h': 'boat',
    'p': 'noun',
    's': [
      {'g': 'A small vessel for travelling on water.'},
    ],
  },
];

Future<Directory> _write(String lang, List<Map<String, Object?>> e) async {
  final dir = await Directory.systemTemp.createTemp('dict');
  for (final f in _pack(lang, e)['']!.entries) {
    await File('${dir.path}/${f.key}').writeAsBytes(f.value);
  }
  return dir;
}

void main() {
  bundledEnglish();
  late Directory tmp;
  late DictionaryService svc;
  late SavedWords kept;

  setUp(() async {
    tmp = await _write('en', _english);
    svc = DictionaryService(
      downloads: PackDownloads(folder: () async => Directory('${tmp.path}/p')),
      bundledEnglish: DirectoryPackSource(tmp),
      allowLive: false,
    );
    kept = SavedWords(file: () async => File('${tmp.path}/saved.json'));
  });

  tearDown(() => tmp.delete(recursive: true));

  Widget app(Widget child) => L10nScope(
    l10n: L10n(deviceLanguage: 'en'),
    child: MaterialApp(home: Scaffold(body: child)),
  );

  Widget sheet() => app(
    DictionarySheet(
      word: 'harbour',
      language: 'en-GB',
      service: svc,
      saved: kept,
      workTitle: 'Coastline',
    ),
  );

  test(
    'a quote\'s words are listed once each, without the punctuation round them',
    () {
      expect(lookupWords('The harbour, the boat; "Harbour!" it\'s -- over.'), [
        'The',
        'harbour',
        'boat',
        "it's",
        'over',
      ]);
    },
  );

  testWidgets('from a quote, a word is pressed and its meaning is shown', (
    t,
  ) async {
    DictionaryService.instance = svc;
    SavedWords.instance = kept;
    addTearDown(() {
      DictionaryService.instance = null;
      SavedWords.instance = null;
    });
    await t.pumpWidget(
      app(
        Builder(
          builder: (c) => TextButton(
            onPressed: () => showQuoteLookup(
              c,
              text: 'The harbour was quiet.',
              language: 'en',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Tap a word to see what it means'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(ActionChip, 'harbour'));
      // the sheet reads its dictionary from files, so it is built where real time passes
      await t.pump(const Duration(seconds: 1));
      await Future<void>.delayed(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    });
    await t.pump(const Duration(seconds: 1));
    expect(find.text('/ˈhɑːbə/'), findsOneWidget);
  });

  testWidgets('a part of speech is said in words and a note\'s list marks '
      'are bullets, not the dictionary\'s tags and asterisks', (t) async {
    await t.runAsync(() async {
      await t.pumpWidget(
        app(
          DictionarySheet(
            word: 'Arbour',
            language: 'en',
            service: svc,
            saved: kept,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pump(const Duration(seconds: 1));
    expect(find.text('proper noun'), findsOneWidget);
    expect(find.text('propn'), findsNothing);
    expect(
      find.text(
        '• As an English surname, from the noun arbour.\n'
        '• As a French surname, variant of Harbour.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('*'), findsNothing);
  });

  testWidgets(
    'a word is defined; a word in its meaning is followed and Back returns',
    (t) async {
      await t.runAsync(() async {
        await t.pumpWidget(sheet());
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      expect(find.text('harbour'), findsWidgets);
      expect(find.text('/ˈhɑːbə/'), findsOneWidget);
      expect(find.textContaining('boat', findRichText: true), findsOneWidget);
      // the paragraph spans the row; its word is at the start of it
      // the lookup does file IO, so the press is made where real time passes
      await t.runAsync(() async {
        await t.tapAt(
          t.getTopLeft(find.textContaining('boat', findRichText: true)) +
              const Offset(8, 8),
        );
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 1));
      expect(
        find.textContaining('small vessel', findRichText: true),
        findsWidgets,
      );
      await t.runAsync(() async {
        await t.tap(find.byTooltip('Back'));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('/ˈhɑːbə/'), findsOneWidget);
    },
  );

  testWidgets(
    'the star keeps the word with its meaning and the list reads it offline',
    (t) async {
      await t.runAsync(() async {
        await t.pumpWidget(sheet());
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byKey(const ValueKey('save-word')));
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 1));
      expect(kept.words.map((w) => w.word), ['harbour']);
      await t.pumpWidget(app(SavedWordsScreen(saved: kept)));
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('harbour'), findsOneWidget);
      expect(find.textContaining('boat'), findsOneWidget);
      expect(find.textContaining('Coastline'), findsOneWidget);
    },
  );

  test(
    'a language with no pack offers one, and once downloaded it works offline',
    () async {
      final files = _pack('de', [
        {
          'h': 'Haus',
          'p': 'noun',
          's': [
            {'g': 'house'},
          ],
        },
      ])['']!;
      final catalogue = {
        'languages': {
          'de': {
            'name': 'German',
            'words': 1,
            'bytes': 100,
            'state': 'complete',
            'files': [
              for (final f in files.entries)
                {
                  'path': 'de/${f.key}',
                  'bytes': f.value.length,
                  'sha256': sha256.convert(f.value).toString(),
                },
            ],
          },
        },
      };
      http.Client client() => MockClient((req) async {
        final p = req.url.path;
        if (p.endsWith('/index.json')) {
          return http.Response(jsonEncode(catalogue), 200);
        }
        final name = p.split('/').last;
        final b = files[name];
        return b == null ? http.Response('', 404) : http.Response.bytes(b, 200);
      });
      final s = DictionaryService(
        downloads: PackDownloads(
          folder: () async => Directory('${tmp.path}/q'),
          client: client,
          base: 'https://example.test/dictionaries',
        ),
        bundledEnglish: DirectoryPackSource(tmp),
        allowLive: false,
      );
      final before = await s.lookup('Haus', 'de');
      expect(before.found, isFalse);
      expect(before.offer?.name, 'German');
      expect(await s.downloads.download('de'), isTrue);
      s.forget('de');
      final after = await s.lookup('haus', 'de-AT');
      expect(after.entries.single.firstMeaning, 'house');
      expect(after.offer, isNull);
    },
  );

  test('a download whose file is damaged fails and keeps nothing', () async {
    final good = utf8.encode('good');
    final s = PackDownloads(
      folder: () async => Directory('${tmp.path}/r'),
      base: 'https://example.test/d',
      client: () => MockClient((req) async {
        if (req.url.path.endsWith('index.json')) {
          return http.Response(
            jsonEncode({
              'languages': {
                'fr': {
                  'name': 'French',
                  'files': [
                    {
                      'path': 'fr/manifest.json',
                      'bytes': 4,
                      'sha256': sha256.convert(good).toString(),
                    },
                  ],
                },
              },
            }),
            200,
          );
        }
        return http.Response('bad!', 200);
      }),
    );
    expect(await s.download('fr'), isFalse);
    expect(s.failed['fr'], 'checksum');
    expect(await s.installed(), isEmpty);
  });

  testWidgets(
    'Wikipedia and the book\'s Fandom wiki answer beside the dictionary, and a missing page says so',
    (t) async {
      final asked = <Uri>[];
      final wiki = WikiLookup(
        () => ApiClient(
          base: Uri.parse('https://tippani.example/api'),
          token: 't',
          client: MockClient((req) async {
            asked.add(req.url);
            return http.Response(
              jsonEncode({
                'wikipedia': {
                  'title': 'Harbour',
                  'extract': 'A harbour is a sheltered body of water.',
                  'url': 'https://en.wikipedia.org/wiki/Harbour',
                },
                'fandom': null,
              }),
              200,
            );
          }),
        ),
      );
      await t.runAsync(() async {
        await t.pumpWidget(
          app(
            DictionarySheet(
              word: 'harbour',
              language: 'en',
              service: svc,
              saved: kept,
              workId: 7,
              wiki: wiki,
            ),
          ),
        );
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      await t.runAsync(() async {
        await t.tap(find.text('Wikipedia'));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('sheltered body of water'), findsOneWidget);
      expect(asked.single.queryParameters['q'], 'harbour');
      expect(asked.single.queryParameters['work_id'], '7');
      await t.runAsync(() async {
        await t.tap(find.text('Fandom'));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('wiki-none')), findsOneWidget);
      expect(asked, hasLength(1)); // the answer was kept, not asked again
    },
  );

  testWidgets('a word in a language with no dictionary to download says no '
      'entry, and does not send the reader to download one', (t) async {
    final none = DictionaryService(
      downloads: PackDownloads(
        folder: () async => Directory('${tmp.path}/p'),
        client: () => MockClient(
          (_) async => http.Response(jsonEncode({'languages': {}}), 200),
        ),
      ),
      bundledEnglish: DirectoryPackSource(tmp),
      allowLive: false,
    );
    await t.runAsync(() async {
      await t.pumpWidget(
        app(
          DictionarySheet(
            word: 'zzyzx',
            language: 'xx',
            service: none,
            saved: kept,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pump(const Duration(seconds: 1));
    expect(find.text('No entry for this word.'), findsOneWidget);
    expect(find.textContaining('Download this language'), findsNothing);
  });

  testWidgets('a long word is read whole at the top of its sheet', (t) async {
    const word = 'antidisestablishmentarianisms';
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await t.pumpWidget(
        app(
          DictionarySheet(
            word: word,
            language: 'en',
            service: svc,
            saved: kept,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pump(const Duration(seconds: 1));
    final p = t.renderObject<RenderParagraph>(find.text(word).first);
    expect(p.didExceedMaxLines, isFalse);
  });

  testWidgets('a saved word names its source in one line, however long the '
      'title', (t) async {
    const title =
        'The Extraordinarily Long and Winding Chronicle of a Title That Never '
        'Ends, Being a Complete and Unabridged Account';
    await t.runAsync(() => kept.save('en', 'harbour', workTitle: title));
    await t.pumpWidget(app(SavedWordsScreen(saved: kept)));
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await t.pump(const Duration(seconds: 1));
    final p = t.renderObject<RenderParagraph>(find.text(title));
    expect(p.maxLines, 1);
  });
}

// The English pack that ships with the app, read the way the app reads it: through the published format.
void bundledEnglish() {
  test('the bundled English pack finds a word, and a word through its inflected form', () async {
    final s = DictionaryService(
      downloads: PackDownloads(
        folder: () async => Directory.systemTemp.createTempSync('none'),
      ),
      bundledEnglish: DirectoryPackSource(Directory('assets/dictionary/en')),
      allowLive: false,
    );
    final water = await s.lookup('water', 'en');
    expect(water.entries.first.firstMeaning, contains('compound'));
    final ran = await s.lookup('ran', 'en');
    expect(ran.entries.map((e) => e.headword), contains('run'));
    final mice = await s.lookup('Mice', 'en-GB');
    expect(mice.entries.map((e) => e.headword), contains('mouse'));
  });
}
