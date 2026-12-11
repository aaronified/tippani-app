import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/reader/font_library.dart';
import 'package:tippani/screens/fonts_screen.dart';

// A reader's own fonts live on the server. It knows what the server lists (`fonts` with id, family, style, weight, format,
// size, sha256), what it is asked to do (list, fetch a file, upload, delete) and what the reader then has: the fonts listed,
// their files on the phone, and what the Fonts screen shows.

class _Server {
  final fonts = <Map<String, Object?>>[];
  final bytes = <int, Uint8List>{};
  final asked = <String>[];
  int next = 1;

  void add(String family, {int weight = 400, String style = 'normal'}) {
    final id = next++;
    bytes[id] = Uint8List.fromList([id, 1, 2, 3, 4, 5, 6, 7]);
    fonts.add({
      'id': id,
      'family': family,
      'style': style,
      'weight': weight,
      'format': 'ttf',
      'size': 8,
      'sha256': '${id.toString().padLeft(12, 'a')}fedcba',
    });
  }

  http.Client client() => MockClient((req) async {
    asked.add('${req.method} ${req.url.path}');
    final path = req.url.path;
    if (req.method == 'GET' && path.endsWith('/fonts')) {
      return http.Response(jsonEncode({'fonts': fonts}), 200);
    }
    final file = RegExp(r'/fonts/(\d+)/file$').firstMatch(path);
    if (req.method == 'GET' && file != null) {
      return http.Response.bytes(bytes[int.parse(file.group(1)!)]!, 200);
    }
    if (req.method == 'POST' && path.endsWith('/fonts')) {
      add('Uploaded Serif');
      return http.Response(jsonEncode(fonts.last), 201);
    }
    final del = RegExp(r'/fonts/(\d+)$').firstMatch(path);
    if (req.method == 'DELETE' && del != null) {
      fonts.removeWhere((f) => f['id'] == int.parse(del.group(1)!));
      return http.Response('', 204);
    }
    return http.Response('', 404);
  });
}

void main() {
  late Directory dir;
  late _Server server;
  late List<String> registered;
  bool online = true;

  FontLibrary lib() => FontLibrary(
    api: () => online
        ? ApiClient(
            base: Uri.parse('https://tippani.example/api'),
            token: 't',
            client: server.client(),
          )
        : null,
    folder: () async => dir,
    register: (family, files) async => registered.add(family),
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('font_library');
    server = _Server();
    registered = [];
    online = true;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('a font on the server is fetched, kept and registered, and is still there offline', () async {
    server.add('Fira Serif');
    server.add('Fira Serif', weight: 700);
    server.add('Gentium');
    final a = lib();
    await a.refresh();
    expect(a.families, ['Fira Serif', 'Gentium']);
    expect(a.fonts, hasLength(3));
    expect(registered.toSet(), {'user:Fira Serif', 'user:Gentium'});
    expect(await a.fileOf(a.fonts.first), isA<File>());
    expect((await a.fileOf(a.fonts.first)).existsSync(), isTrue);

    online = false;
    final b = lib();
    await b.refresh();
    expect(b.families, ['Fira Serif', 'Gentium']);
  });

  test(
    'a font removed on the server goes from the phone at the next refresh',
    () async {
      server.add('Fira Serif');
      server.add('Gentium');
      final a = lib();
      await a.refresh();
      final gone = a.fonts.last;
      final file = await a.fileOf(gone);
      expect(file.existsSync(), isTrue);
      server.fonts.removeWhere((f) => f['id'] == gone.id);
      await a.refresh();
      expect(a.families, ['Fira Serif']);
      expect(file.existsSync(), isFalse);
    },
  );

  test(
    'the page is told each font as a face with an address on the loopback',
    () async {
      server.add('Gentium', style: 'italic');
      final a = lib();
      await a.refresh();
      final face = a.faces('http://127.0.0.1:9').single;
      expect(face['family'], 'Gentium');
      expect(face['style'], 'italic');
      expect(face['url'], 'http://127.0.0.1:9/ufont/${a.fonts.single.id}.ttf');
    },
  );

  test(
    'removing a font asks the server to and the list no longer has it',
    () async {
      server.add('Fira Serif');
      server.add('Gentium');
      final a = lib();
      await a.refresh();
      await a.remove(a.fonts.first);
      expect(server.asked, contains('DELETE /api/fonts/1'));
      expect(a.families, ['Gentium']);
    },
  );

  testWidgets(
    'the Fonts screen lists the built-in faces and the reader\'s own, adds one and removes one',
    (t) async {
      server.add('Fira Serif');
      final a = lib();
      await t.runAsync(() => a.refresh());
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            home: FontsScreen(
              library: a,
              pick: () async => (
                name: 'Uploaded-Serif-Regular.ttf',
                bytes: Uint8List.fromList([1, 2, 3]),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      for (final name in [
        'Libron',
        'Atkinson Hyperlegible',
        'Literata',
        'Fira Serif',
      ]) {
        expect(find.text(name), findsOneWidget);
      }

      await t.runAsync(() async {
        await t.tap(find.byKey(const ValueKey('add-font')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pump();
      expect(server.asked, contains('POST /api/fonts'));
      expect(find.text('Uploaded Serif'), findsOneWidget);

      await t.tap(find.byTooltip('Remove').first);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Remove'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await t.pump();
      expect(server.asked.where((r) => r.startsWith('DELETE')), hasLength(1));
    },
  );
}
