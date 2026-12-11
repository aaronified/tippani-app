import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/reader/reader_server.dart';

Future<(int, List<int>, HttpHeaders)> _get(
  String url, {
  Map<String, String> headers = const {},
}) async {
  final c = HttpClient();
  try {
    final r = await c.getUrl(Uri.parse(url));
    headers.forEach(r.headers.set);
    final res = await r.close();
    final body = <int>[];
    await for (final b in res) {
      body.addAll(b);
    }
    return (res.statusCode, body, res.headers);
  } finally {
    c.close(force: true);
  }
}

void main() {
  late ReaderServer server;
  late File book;

  setUp(() async {
    HttpOverrides.global = null;
    server = ReaderServer(
      assets: (k) async => k == 'assets/reader/tippani.js'
          ? ByteData.view(Uint8List.fromList('export {}'.codeUnits).buffer)
          : throw Exception('missing'),
    );
    await server.start();
    final dir = await Directory.systemTemp.createTemp('reader');
    book = File('${dir.path}/b.epub')
      ..writeAsBytesSync(List.generate(1000, (i) => i % 251));
  });

  tearDown(() => server.stop());

  test(
    'a module is served as JavaScript and a missing file is not found',
    () async {
      final (code, _, h) = await _get('${server.origin}/tippani.js');
      expect(code, 200);
      expect(h.contentType?.mimeType, 'text/javascript');
      expect((await _get('${server.origin}/nope.js')).$1, 404);
      expect((await _get('${server.origin}/../pubspec.yaml')).$1, isNot(200));
    },
  );

  test(
    'the book is served whole and by range, and only under its own token',
    () async {
      final url = server.offer(book);
      final (code, body, _) = await _get(url);
      expect(code, 200);
      expect(body, book.readAsBytesSync());

      final (pcode, part, ph) = await _get(
        url,
        headers: {'range': 'bytes=10-19'},
      );
      expect(pcode, 206);
      expect(part, book.readAsBytesSync().sublist(10, 20));
      expect(ph.value('content-range'), 'bytes 10-19/1000');

      final other = url.replaceFirst(RegExp(r'/book/[^/]+/'), '/book/guess/');
      expect((await _get(other)).$1, 404);
    },
  );
}
