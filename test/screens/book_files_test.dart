import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/screens/listen/work_formats.dart';

// A reader opens a book held in their Grimmory. Its file types are drawn on its page, a press downloads one, and a press
// on a file already on the phone opens it. This knows the screen and what the server answers to the ticket call
// (`url`, `access_token`, `format`, `extension`, `size_kb`), and nothing of how the app keeps the file.

Work _book({List<Map<String, Object?>>? formats}) => Work(
  id: 7,
  kind: WorkKind.book,
  title: 'Dune',
  creator: 'Frank Herbert',
  year: 1965,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: 11,
  details: WorkDetails.fromJson({'formats': formats ?? const []}),
);

void main() {
  late Directory dir;
  late List<String> asked;
  late List<Map<String, String>> fetched;
  late List<String> opened;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('book_files_test');
    asked = [];
    fetched = [];
    opened = [];
  });
  tearDown(() => dir.deleteSync(recursive: true));

  BookFiles files({bool fail = false}) => BookFiles(
    ticket: (sid, format) async {
      asked.add('$sid/$format');
      return GrimmoryFileTicket.fromJson({
        'url':
            'https://grimmory.example/api/v1/books/11/content?bookType=$format',
        'access_token': 'tok-123',
        'format': format,
        'extension': format.toLowerCase(),
        'size_kb': 1,
      });
    },
    folder: () async => dir,
    client: () => MockClient.streaming((req, body) async {
      fetched.add({
        'url': '${req.url}',
        'auth': req.headers['Authorization'] ?? '',
      });
      if (fail) return http.StreamedResponse(const Stream.empty(), 403);
      return http.StreamedResponse(
        Stream.fromIterable([
          [1, 2, 3],
          [4, 5],
        ]),
        200,
        contentLength: 5,
      );
    }),
    opener: (p) async => opened.add(p),
  );

  Future<void> show(WidgetTester t, BookFiles f, Work w) => t.pumpWidget(
    L10nScope(
      l10n: L10n(deviceLanguage: 'en'),
      child: ListenScope(
        kit: null,
        editions: null,
        bookFiles: f,
        child: MaterialApp(
          home: Scaffold(body: WorkFormats(work: w, quotes: 0)),
        ),
      ),
    ),
  );

  final epub = [
    {'format': 'EPUB', 'extension': 'epub', 'source': 'grimmory'},
  ];

  testWidgets('a book shows a tile for each file type the server names', (
    t,
  ) async {
    final w = _book(
      formats: [
        ...epub,
        {'format': 'PDF', 'extension': 'pdf', 'source': 'grimmory'},
      ],
    );
    await show(t, files(), w);
    await t.pumpAndSettle();
    expect(find.text('EPUB'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.byTooltip('EPUB · Tap to download'), findsOneWidget);
  });

  testWidgets(
    'pressing a file type downloads it from where the server said, with the token, and it is then on the phone',
    (t) async {
      final f = files();
      await show(t, f, _book(formats: epub));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      await t.pumpAndSettle();
      expect(asked, ['11/EPUB']);
      expect(fetched.single['url'], contains('bookType=EPUB'));
      expect(fetched.single['auth'], 'Bearer tok-123');
      expect(find.byTooltip('EPUB · Offline'), findsOneWidget);
      // pressing it now opens the file that was saved
      await t.tap(find.byTooltip('EPUB · Offline'));
      await t.pumpAndSettle();
      expect(opened, hasLength(1));
      await t.runAsync(() async {
        expect(File(opened.single).readAsBytesSync(), [1, 2, 3, 4, 5]);
      });
    },
  );

  testWidgets('pressing a tile starts the download', (t) async {
    final f = files();
    await show(t, f, _book(formats: epub));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.byTooltip('EPUB · Tap to download'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(find.byTooltip('EPUB · Offline'), findsOneWidget);
  });

  testWidgets(
    'a refused download says so, leaves no half file, and can be tried again',
    (t) async {
      final f = files(fail: true);
      await show(t, f, _book(formats: epub));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      await t.pumpAndSettle();
      expect(
        find.byTooltip('EPUB · Download failed, tap to try again'),
        findsOneWidget,
      );
      await t.runAsync(() async {
        final left = dir.existsSync()
            ? dir.listSync(recursive: true).whereType<File>().toList()
            : <File>[];
        expect(left, isEmpty);
      });
    },
  );

  testWidgets(
    'a file already on the phone shows as offline on opening the page',
    (t) async {
      final f = files();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      final again = files();
      await t.runAsync(() => again.refresh(7, ['EPUB']));
      await show(t, again, _book(formats: epub));
      await t.pumpAndSettle();
      expect(find.byTooltip('EPUB · Offline'), findsOneWidget);
    },
  );

  testWidgets('the audiobook is not a file type tile', (t) async {
    final w = _book(
      formats: [
        {'format': 'AUDIOBOOK', 'extension': 'm4b', 'source': 'grimmory'},
      ],
    );
    await show(t, files(), w);
    await t.pumpAndSettle();
    expect(find.text('AUDIOBOOK'), findsNothing);
  });

  testWidgets(
    'a refused download says why in a message, with a way to try again',
    (t) async {
      final f = files(fail: true);
      await show(t, f, _book(formats: epub));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      await t.pump();
      expect(find.textContaining('Download failed: '), findsOneWidget);
      expect(find.textContaining('403'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    },
  );

  testWidgets(
    'a server with no file to hand out is told in words, not left silent',
    (t) async {
      final f = BookFiles(
        ticket: (_, _) async => null,
        folder: () async => dir,
      );
      await show(t, f, _book(formats: epub));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      await t.pump();
      expect(find.textContaining('Tippani 3.17'), findsOneWidget);
    },
  );

  testWidgets(
    'a finished download is announced, and the file is listed for the Downloads screen',
    (t) async {
      final f = files();
      await show(t, f, _book(formats: epub));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await f.download(workId: 7, serverId: 11, format: 'EPUB');
      });
      await t.pump();
      expect(find.text('Saved EPUB. Press it again to read.'), findsOneWidget);
      late List<BookFileEntry> all;
      await t.runAsync(() async => all = await f.listAll());
      expect(all.map((e) => '${e.workId}/${e.format}/${e.bytes}'), [
        '7/EPUB/5',
      ]);
    },
  );
}
