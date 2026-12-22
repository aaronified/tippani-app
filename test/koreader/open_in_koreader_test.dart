import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/koreader/koreader_opener.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/downloads_tab.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/fake_abs.dart';
import '../support/fake_koreader.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/work_page_rig.dart';

/// "OPEN IN KOREADER" (ADR-0099): a book file the phone holds has a button that hands it to KOReader, on its Downloads row
/// and on the book's page. It knows the two screens, the button's name, what the stand-in KOReader was asked to open and
/// what the reader is told when KOReader is not there; the file's own name on disk (`<id>/EPUB.epub`) is how the
/// stand-in book folder is laid out.
void main() {
  late Directory dir;
  late FakeKoreaderOpener ko;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('open_ko');
    ko = FakeKoreaderOpener();
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(FakeListenBackend());
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Work work(int id, String title) => Work(
    id: id,
    kind: WorkKind.book,
    title: title,
    creator: '',
    year: null,
    language: '',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  BookFiles filesOn(Map<String, String> held) {
    for (final e in held.entries) {
      final p = '${dir.path}/${e.key}';
      Directory(File(p).parent.path).createSync(recursive: true);
      File(p).writeAsBytesSync(List.filled(2048, 1));
    }
    return BookFiles(
      ticket: (_, _) async => null,
      folder: () async => dir,
      workOf: (id) async => work(id, 'Dune'),
    );
  }

  Future<void> showDownloads(WidgetTester t, BookFiles files) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.runAsync(() async {
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: ListenScope(
            kit: kit,
            editions: null,
            bookFiles: files,
            child: KoreaderScope(
              service: null,
              opener: ko,
              child: MaterialApp(home: DownloadsTab(kit: kit)),
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump();
  }

  group('on the Downloads tab', () {
    testWidgets('a book file has the button and pressing it hands that file '
        'to KOReader', (t) async {
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      expect(find.byTooltip('Open in KOReader'), findsOneWidget);
      await t.tap(find.byTooltip('Open in KOReader'));
      await t.pump();
      expect(ko.opened, ['${dir.path}/7/EPUB.epub']);
    });

    testWidgets('pressing the row itself opens the book in KOReader, now that '
        'the app has no reader of its own (ADR-0101)', (t) async {
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      await t.tap(find.text('Dune'));
      await t.pump();
      expect(ko.opened, ['${dir.path}/7/EPUB.epub']);
    });

    testWidgets('with Readest chosen the button says so, and so does the '
        'refusal', (t) async {
      await ko.choose(EbookReader.readest);
      ko.answer = KoreaderOpen.notInstalled;
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      expect(find.byTooltip('Open in KOReader'), findsNothing);
      await t.tap(find.byTooltip('Open in Readest'));
      await t.pump();
      expect(
        find.text('Readest is not installed on this phone.'),
        findsOneWidget,
      );
      expect(find.text('Get Readest'), findsOneWidget);
    });

    testWidgets('each file has its own button', (t) async {
      await showDownloads(
        t,
        filesOn({'7/EPUB.epub': 'Dune', '8/PDF.pdf': 'Emma'}),
      );
      expect(find.byTooltip('Open in KOReader'), findsNWidgets(2));
    });

    testWidgets('a file KOReader cannot read has no button', (t) async {
      await showDownloads(t, filesOn({'7/ZIP.zip': 'Dune'}));
      expect(find.byTooltip('Open in KOReader'), findsNothing);
    });

    testWidgets('a phone that is not Android\'s has no button', (t) async {
      ko.supported = false;
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      expect(find.byTooltip('Open in KOReader'), findsNothing);
      expect(find.text('Dune'), findsOneWidget);
    });

    testWidgets('without KOReader the reader is told so, plainly, and can go '
        'to its page', (t) async {
      ko.answer = KoreaderOpen.notInstalled;
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      await t.tap(find.byTooltip('Open in KOReader'));
      await t.pump();
      expect(find.text('KOReader is not installed on this phone.'), findsOne);
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Get KOReader'));
      await t.pump();
      expect(ko.pageShown, 1);
    });

    testWidgets('a refusal from KOReader is said, with no link to a page it '
        'does not need', (t) async {
      ko.answer = KoreaderOpen.failed;
      await showDownloads(t, filesOn({'7/EPUB.epub': 'Dune'}));
      await t.tap(find.byTooltip('Open in KOReader'));
      await t.pump();
      expect(find.text('KOReader could not open this book.'), findsOneWidget);
      expect(find.text('Get KOReader'), findsNothing);
    });
  });

  group('on a book\'s page', () {
    Future<WorkPageRig> page(
      WidgetTester t, {
      required Map<String, String> held,
    }) async {
      final files = filesOn(held);
      final rig = await WorkPageRig.open(
        t,
        record: {
          'formats': [
            {'format': 'EPUB', 'extension': 'epub', 'source': 'grimmory'},
          ],
        },
        around: (p) => ListenScope(
          kit: null,
          editions: null,
          bookFiles: files,
          child: KoreaderScope(service: null, opener: ko, child: p),
        ),
      );
      await t.runAsync(() async {
        await files.refresh(rig.workId, ['EPUB']);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await t.pumpAndSettle();
      return rig;
    }

    testWidgets('a book whose file is on the phone has the button, and it '
        'opens that file', (t) async {
      final rig = await page(t, held: {'1/EPUB.epub': 'Walden'});
      expect(await WorkPageRig.offers(t, 'Open in KOReader'), isTrue);
      await WorkPageRig.press(t, 'Open in KOReader');
      expect(ko.opened, ['${dir.path}/${rig.workId}/EPUB.epub']);
    });

    testWidgets('a book whose file is not on the phone has none', (t) async {
      await page(t, held: {});
      expect(await WorkPageRig.offers(t, 'Open in KOReader'), isFalse);
    });

    testWidgets('a phone that is not Android\'s has none', (t) async {
      ko.supported = false;
      await page(t, held: {'1/EPUB.epub': 'Walden'});
      expect(await WorkPageRig.offers(t, 'Open in KOReader'), isFalse);
    });
  });
}
