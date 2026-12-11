import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/reader/bookmarks.dart';

// A bookmark is a place the reader kept: the page they marked is marked when they come back, reflowing the text does not lose
// it, a name they give it is kept, and a bookmark made on another device is here. Declared exception: the test names the
// server's /bookmarks addresses and fields, because that contract is what is being kept.

void main() {
  late Directory tmp;
  final rows = <Map<String, Object?>>[];
  int next = 1;

  Bookmarks make() => Bookmarks(
    file: () async => File('${tmp.path}/b.json'),
    remote: () => ServerBookmarks(
      () => ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 't',
        client: MockClient((req) async {
          if (req.method == 'GET') {
            return http.Response(jsonEncode({'bookmarks': rows}), 200);
          }
          if (req.method == 'POST') {
            final b = jsonDecode(req.body) as Map<String, Object?>;
            final row = {...b, 'id': next++};
            rows.add(row);
            return http.Response(jsonEncode(row), 201);
          }
          if (req.method == 'DELETE') {
            rows.removeWhere((r) => req.url.path.endsWith('/${r['id']}'));
            return http.Response('', 204);
          }
          final b = jsonDecode(req.body) as Map<String, Object?>;
          rows
              .firstWhere((r) => req.url.path.endsWith('/${r['id']}'))
              .addAll(b);
          return http.Response('{}', 200);
        }),
      ),
    ),
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('bm');
    rows.clear();
    next = 1;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a marked page is found again, and when the text has reflowed within half a page', () async {
    final s = make();
    await s.add(5, 'epubcfi(/6/10)', 0.25, chapter: 'Harbour');
    expect(s.at(5, 'epubcfi(/6/10)', 0.25), isNotNull);
    expect(s.at(5, 'epubcfi(/6/12)', 0.255, reach: 0.01), isNotNull);
    expect(s.at(5, 'epubcfi(/6/12)', 0.4, reach: 0.01), isNull);
    expect(s.at(6, 'epubcfi(/6/10)', 0.25), isNull);
  });

  test('a bookmark reaches the server with its name, is removed there, and one made elsewhere comes here', () async {
    final a = make();
    final b = await a.add(5, 'epubcfi(/6/10)', 0.25, chapter: 'Harbour');
    expect(rows.single['location'], 'epubcfi(/6/10)');
    await a.rename(b, 'Where the ship comes in');
    expect(rows.single['label'], 'Where the ship comes in');

    rows.add({
      'id': 40,
      'work_id': 5,
      'location': 'epubcfi(/6/30)',
      'label': 'From the web',
      'fraction': 0.6,
    });
    final c = make();
    await c.sync(5);
    expect(c.of(5).map((m) => m.title), [
      'Where the ship comes in',
      'From the web',
    ]);

    await c.remove(c.of(5).first);
    expect(rows.map((r) => r['id']), [40]);
    rows.clear();
    await c.sync(5);
    expect(c.of(5), isEmpty);
  });
}
