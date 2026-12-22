import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/dictionary/saved_words.dart';

// A word saved on the phone is on the server, and one saved on the web is on the phone. Declared exception: the test names
// the server's saved-words addresses and fields, because that contract is what is being kept.

void main() {
  late Directory tmp;
  final rows = <Map<String, Object?>>[];
  final asked = <String>[];
  int next = 1;

  SavedWords make() => SavedWords(
    file: () async => File('${tmp.path}/w.json'),
    remote: () => ServerSavedWords(
      () => ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 't',
        client: MockClient((req) async {
          asked.add('${req.method} ${req.url.path}');
          if (req.method == 'GET') {
            return http.Response(jsonEncode({'saved_words': rows}), 200);
          }
          if (req.method == 'POST') {
            final b = jsonDecode(req.body) as Map<String, Object?>;
            final row = {
              ...b,
              'id': next++,
              'created_at': '2026-12-01 10:00:00',
            };
            rows.add(row);
            return http.Response(jsonEncode(row), 201);
          }
          if (req.method == 'DELETE') {
            rows.removeWhere((r) => req.url.path.endsWith('/${r['id']}'));
            return http.Response('', 204);
          }
          return http.Response('{}', 200);
        }),
      ),
    ),
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sw');
    rows.clear();
    asked.clear();
    next = 1;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a saved word reaches the server, and a word saved on the web reaches the phone', () async {
    final a = make();
    await a.save('en', 'harbour');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(rows.single['word'], 'harbour');
    expect(a.words.single.serverId, 1);

    rows.add({
      'id': 9,
      'language': 'de',
      'word': 'Haus',
      'note': 'house',
      'entry': jsonEncode({
        'h': 'Haus',
        's': [
          {'g': 'house'},
        ],
      }),
      'created_at': '2026-12-02 09:00:00',
    });
    final b = make();
    await b.load();
    await b.sync();
    expect(b.words.map((w) => w.word).toSet(), {'harbour', 'Haus'});
    expect(b.words.firstWhere((w) => w.word == 'Haus').firstMeaning, 'house');

    await b.remove(b.words.firstWhere((w) => w.word == 'harbour'));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(rows.map((r) => r['word']), ['Haus']);
  });

  test('a word removed on the web leaves the phone at the next sync', () async {
    final a = make();
    await a.save('en', 'harbour');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    rows.clear();
    await a.sync();
    expect(a.words, isEmpty);
  });
}
