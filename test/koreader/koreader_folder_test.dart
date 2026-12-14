import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/koreader/koreader_folder_sync.dart';
import 'package:tippani/koreader/koreader_opener.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/fake_koreader.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

/// "IMPORT FROM KOREADER" (ADR-0099): the reader chooses the folder the plugin writes into and presses Import. They see
/// what was read, and the highlights wait in the import queue to be approved. It knows the Settings row, the buttons and
/// sentences, the stand-in server's queue (what files it was sent), and the file names and fields of the plugin's schema
/// (`<md5>.json`: version, md5, title, authors, percentage, updated_at, annotations). The book's place is read back through
/// the reader's own memory of it, because the reader that would act on it is a web view no test can open.
void main() {
  late FakeServer server;
  late MemoryKoreaderFolder folder;
  late Directory books;
  late MemoryLibrary lib;
  late Work walden;
  late FakeKoreaderOpener ko;

  // a book file small enough that KOReader's partial MD5 of it is the MD5 of the whole file
  final bytes = utf8.encode('the contents of the Walden epub');
  final md5Walden = md5.convert(bytes).toString();

  String sidecar({
    String? md5,
    String title = 'Walden',
    String authors = 'Henry David Thoreau',
    double percentage = 0.42,
    String updated = '2026-12-10 09:00:00 UTC',
    List<Map<String, String>>? notes,
  }) => jsonEncode({
    'version': 1,
    'md5': md5 ?? md5Walden,
    'title': title,
    'authors': authors,
    'format': 'epub',
    'position': '/body/DocFragment[7]/body/p[3]',
    'percentage': percentage,
    'device': 'Kobo Libra',
    'device_id': 'ABC123',
    'updated_at': updated,
    'annotations':
        notes ??
        [
          {
            'text':
                'I went to the woods because I wished to live deliberately.',
            'note': 'the one',
            'chapter': 'Where I Lived',
            'color': 'yellow',
            'datetime': '2026-12-09 20:15:00',
            'pos0': '/body/DocFragment[7]/body/p[3]/text().0',
            'pos1': '/body/DocFragment[7]/body/p[3]/text().60',
          },
          {
            'text': 'The mass of men lead lives of quiet desperation.',
            'note': '',
            'chapter': 'Economy',
            'color': '',
            'datetime': '2026-12-09 20:20:00',
            'pos0': '',
            'pos1': '',
          },
        ],
  });

  Future<void> open(
    WidgetTester t, {
    bool pair = true,
    bool withFile = true,
    bool withImports = true,
    bool android = true,
    Map<String, Object> prefs = const {},
  }) async {
    ko = FakeKoreaderOpener();
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    books = Directory.systemTemp.createTempSync('ko_folder');
    addTearDown(() => books.deleteSync(recursive: true));
    folder = MemoryKoreaderFolder(supported: android);
    late AppController c;
    late SettingsStore store;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
        ...prefs,
      });
      server = FakeServer()..features.addAll(['koreader-setup']);
      store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      c = AppController(store, clientFactory: server.factory);
      await c.load();
      if (pair) await c.pair('ABCD2345', 'My phone');
      await c.refresh();
      lib = MemoryLibrary();
      walden = await lib.addWork(
        const WorkDraft(
          title: 'Walden',
          kind: WorkKind.book,
          creator: 'Henry David Thoreau',
        ),
      );
      if (withFile) {
        Directory('${books.path}/${walden.id}').createSync();
        File('${books.path}/${walden.id}/EPUB.epub').writeAsBytesSync(bytes);
      }
    });
    final files = BookFiles(
      ticket: (_, _) async => null,
      folder: () async => books,
      workOf: (id) => lib.work(id),
    );
    final imports = PairedImportService(c, poll: Duration.zero);
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          imports: imports,
          koreader: PairedKoreader(c),
          koreaderOpener: ko,
          koreaderSync: KoreaderFolderSync(
            folder: folder,
            prefs: SharedPreferences.getInstance,
            files: files.listAll,
            library: lib,
            imports: withImports ? imports : null,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await openSettingsEntry(t, 'KOReader and Readest');
  }

  /// A press that does real file reading: the test clock is let go for a moment so it can finish.
  Future<void> press(WidgetTester t, String label) async {
    await t.runAsync(() async {
      await t.tap(find.text(label));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
  }

  testWidgets('the folder is chosen by a press, and nothing is read before '
      'Import is pressed', (t) async {
    await open(t);
    expect(find.text('No folder chosen.'), findsOneWidget);
    expect(find.text('Import from KOReader'), findsNothing);
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    expect(find.text('koreader-sync'), findsOneWidget);
    await t.pump(const Duration(hours: 1));
    expect(folder.reads, 0);
    expect(server.importUploads, isEmpty);
  });

  testWidgets('Import queues the highlights, under the '
      'library\'s own book', (t) async {
    await open(t);
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(find.text('Read 1 book.'), findsOneWidget);
    expect(
      find.text('2 highlights are waiting in Pending imports.'),
      findsOneWidget,
    );
    final up = server.importUploads.single;
    expect(up.as, 'md');
    expect(up.text, contains('title: Walden'));
    expect(up.text, contains('author: Henry David Thoreau'));
    expect(
      up.text,
      contains('> I went to the woods because I wished to live deliberately.'),
    );
    expect(up.text, contains('## Where I Lived'));
    expect(up.text, contains('- note: the one'));
    expect(up.text, contains('- date: 2026-12-09'));
    expect(up.text, contains('> The mass of men lead lives'));
  });

  testWidgets('a Readest annotation export in the folder is imported like a '
      'sidecar, and only its highlights', (t) async {
    await open(t);
    folder.files['walden.json'] = utf8.encode(
      jsonEncode({
        r'$format': 'readest-annotations',
        'version': 1,
        'exportedAt': 1797000000000,
        'book': {
          'title': 'Walden',
          'author': 'Henry David Thoreau',
          'hash': md5Walden,
        },
        'annotations': [
          {
            'id': 'a',
            'type': 'annotation',
            'cfi': 'epubcfi(/6/8)',
            'text': 'Simplify, simplify.',
            'note': 'twice',
            'createdAt': 1796900000000,
          },
          {'id': 'b', 'type': 'bookmark', 'cfi': 'epubcfi(/6/9)', 'note': ''},
        ],
      }),
    );
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(
      find.text('1 highlight is waiting in Pending imports.'),
      findsOneWidget,
    );
    final up = server.importUploads.single;
    expect(up.text, contains('title: Walden'));
    expect(up.text, contains('> Simplify, simplify.'));
    expect(up.text, contains('- note: twice'));
  });

  testWidgets('the reader chooses which app books open in', (t) async {
    await open(t);
    expect(ko.reader.value, EbookReader.koreader);
    await t.tap(find.text('Readest'));
    await t.pumpAndSettle();
    expect(ko.reader.value, EbookReader.readest);
  });

  testWidgets('pressing Import again sends nothing a second time', (t) async {
    await open(t);
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    await press(t, 'Import from KOReader');
    expect(server.importUploads, hasLength(1));
    expect(find.text('Already imported earlier: 2.'), findsOneWidget);
    expect(find.text('Nothing new.'), findsOneWidget);
  });

  testWidgets('a highlight added later is sent alone', (t) async {
    await open(t);
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    folder.files['$md5Walden.json'] = utf8.encode(
      sidecar(
        notes: [
          {
            'text': 'The mass of men lead lives of quiet desperation.',
            'note': '',
            'chapter': 'Economy',
            'color': '',
            'datetime': '',
            'pos0': '',
            'pos1': '',
          },
          {
            'text': 'Simplify, simplify.',
            'note': '',
            'chapter': 'Where I Lived',
            'color': '',
            'datetime': '',
            'pos0': '12@40,200',
            'pos1': '12@90,200',
          },
        ],
      ),
    );
    await press(t, 'Import from KOReader');
    expect(server.importUploads, hasLength(2));
    expect(server.importUploads.last.text, contains('> Simplify, simplify.'));
    expect(
      server.importUploads.last.text,
      isNot(contains('quiet desperation')),
    );
  });

  testWidgets('a book not on the phone is found by title and author, and the '
      'queue names it as the library does', (t) async {
    await open(t, withFile: false);
    folder.files['other.json'] = utf8.encode(
      sidecar(
        md5: 'f' * 32,
        title: 'WALDEN.',
        authors: 'Thoreau',
        percentage: 0.5,
      ),
    );
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(server.importUploads.single.text, contains('title: Walden\n'));
    expect(
      server.importUploads.single.text,
      contains('author: Henry David Thoreau'),
    );
  });

  testWidgets('a book the library does not have is queued under the title '
      'KOReader gave it', (t) async {
    await open(t);
    folder.files['x.json'] = utf8.encode(
      sidecar(
        md5: 'a' * 32,
        title: 'Rare Find',
        authors: 'A. Nonymous\nB. Other',
      ),
    );
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(server.importUploads.single.text, contains('title: Rare Find'));
    expect(
      server.importUploads.single.text,
      contains('author: A. Nonymous, B. Other'),
    );
  });

  testWidgets('files that are not the plugin\'s are passed over and said so', (
    t,
  ) async {
    await open(t);
    folder.files['notes.json'] = utf8.encode('{"hello": 1}');
    folder.files['broken.json'] = utf8.encode('not json at all');
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(find.text('Read 1 book.'), findsOneWidget);
    expect(
      find.text('Passed over 2 files that were not readable KOReader notes.'),
      findsOneWidget,
    );
  });

  testWidgets('with no import queue to send to, the highlights wait', (
    t,
  ) async {
    await open(t, withImports: false);
    folder.files['$md5Walden.json'] = utf8.encode(sidecar());
    await press(t, 'Choose folder');
    await press(t, 'Import from KOReader');
    expect(
      find.text(
        'Highlights wait for a paired server. Pair this phone and import again.',
      ),
      findsOneWidget,
    );
    expect(server.importUploads, isEmpty);
  });

  testWidgets('a folder that can no longer be read says so', (t) async {
    await open(t);
    await press(t, 'Choose folder');
    folder.gone = true;
    await press(t, 'Import from KOReader');
    expect(
      find.text('The folder cannot be read any more. Choose it again.'),
      findsOneWidget,
    );
  });

  testWidgets('Stop using this folder forgets it', (t) async {
    await open(t);
    await press(t, 'Choose folder');
    await press(t, 'Stop using this folder');
    expect(find.text('No folder chosen.'), findsOneWidget);
  });

  testWidgets('a phone that is not Android\'s sees no folder section', (
    t,
  ) async {
    await open(t, android: false);
    expect(find.text('KOReader folder'), findsNothing);
    expect(find.text('Choose folder'), findsNothing);
  });
}
