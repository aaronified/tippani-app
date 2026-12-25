// The dictionary sheet (issue #385): Wiktionary out of reach is not a missing word, the Wikipedia and Fandom tabs show
// only where the server offers the lookup, and a dictionary downloaded behind the sheet is used at once. It knows what
// Wiktionary answers (404 for a word it has not) and the published pack format a download keeps.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/dictionary/dictionary_service.dart';
import 'package:tippani/dictionary/lookup_sheet.dart';
import 'package:tippani/dictionary/pack.dart';
import 'package:tippani/dictionary/pack_downloads.dart';
import 'package:tippani/dictionary/saved_words.dart';
import 'package:tippani/dictionary/wiki_lookup.dart';
import 'package:tippani/dictionary/wiktionary_live.dart';
import 'package:tippani/l10n/l10n.dart';

/// A pack of one German word, as a download leaves it on the phone.
Future<void> _keepGerman(Directory packs) async {
  final d = await Directory('${packs.path}/de').create(recursive: true);
  final files = <String, List<int>>{
    'manifest.json': utf8.encode(
      jsonEncode({
        'format': 1,
        'language': 'de',
        'name': 'de',
        'sources': {
          'w': {'page_url': 'https://de.wiktionary.org/wiki/{title}'},
        },
        'entries': [
          {'f': 'e0000.jsonl.gz', 'n': 0, 'count': 1},
        ],
        'index': [
          {'f': 'i0000.tsv.gz', 'first': ''},
        ],
      }),
    ),
    'e0000.jsonl.gz': gzip.encode(
      utf8.encode(
        jsonEncode({
          'h': 'Haus',
          'p': 'noun',
          's': [
            {'g': 'house'},
          ],
        }),
      ),
    ),
    'i0000.tsv.gz': gzip.encode(utf8.encode('haus\t0\t')),
    'ready.json': utf8.encode('{}'),
  };
  for (final f in files.entries) {
    await File('${d.path}/${f.key}').writeAsBytes(f.value);
  }
}

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('leftovers_dict'));
  tearDown(() => tmp.deleteSync(recursive: true));

  DictionaryService service(Future<http.Response> Function() wiktionary) =>
      DictionaryService(
        downloads: PackDownloads(
          folder: () async => Directory('${tmp.path}/p'),
          client: () => MockClient(
            (_) async => http.Response(jsonEncode({'languages': {}}), 200),
          ),
        ),
        bundledEnglish: DirectoryPackSource(tmp),
        live: WiktionaryLive(client: () => MockClient((_) => wiktionary())),
      );

  Future<void> real(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(
    WidgetTester t,
    DictionaryService s, {
    WikiLookup? wiki,
  }) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(
            body: DictionarySheet(
              word: 'Haus',
              language: 'de',
              service: s,
              saved: SavedWords(
                file: () async => File('${tmp.path}/saved.json'),
              ),
              wiki: wiki,
            ),
          ),
        ),
      ),
    );
    await real(t);
  }

  testWidgets('with Wiktionary out of reach the sheet says so, not that there '
      'is no entry', (t) async {
    await show(t, service(() async => throw const SocketException('off')));
    expect(find.textContaining('could not be reached'), findsOneWidget);
    expect(find.textContaining('No German entry'), findsNothing);
    await show(t, service(() async => http.Response('', 503)));
    expect(find.textContaining('could not be reached'), findsOneWidget);
    // a word Wiktionary does not have
    await show(t, service(() async => http.Response('', 404)));
    expect(find.text('No German entry for this word.'), findsOneWidget);
    expect(find.textContaining('could not be reached'), findsNothing);
  });

  testWidgets('a dictionary downloaded behind the sheet is looked in at once', (
    t,
  ) async {
    final s = service(() async => http.Response('', 404));
    await show(t, s);
    expect(find.text('No German entry for this word.'), findsOneWidget);
    await t.runAsync(() async {
      await _keepGerman(Directory('${tmp.path}/p'));
      // what Settings > Dictionaries does once a download is whole
      s.forget('de');
    });
    await real(t);
    expect(find.textContaining('house'), findsOneWidget);
    expect(find.text('No German entry for this word.'), findsNothing);
  });

  test('a server offers the lookup when it says so, and never with no '
      'server', () {
    Capabilities server(Set<String> features) => Capabilities(
      version: '3.20',
      apiRevision: 30,
      minClientRevision: 1,
      features: features,
    );
    bool offers(bool paired, [Capabilities? c]) =>
        WikiLookup.serverOffers(paired: paired, server: c);
    expect(offers(false), isFalse);
    expect(offers(false, server({'wiki-lookup'})), isFalse);
    expect(offers(true, server({'wiki-lookup'})), isTrue);
    expect(offers(true, server({})), isFalse);
    // not asked yet, or not answering
    expect(offers(true), isTrue);
  });

  testWidgets('the Wikipedia and Fandom tabs show only where the lookup is '
      'offered', (t) async {
    final s = service(() async => http.Response('', 404));
    await show(t, s, wiki: WikiLookup(() => null, offered: () => false));
    expect(find.text('Wikipedia'), findsNothing);
    expect(find.text('Fandom'), findsNothing);
    await show(t, s, wiki: WikiLookup(() => null, offered: () => true));
    expect(find.text('Wikipedia'), findsOneWidget);
    expect(find.text('Fandom'), findsOneWidget);
  });
}
