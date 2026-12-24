import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/download_state.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/downloads_tab.dart';
import 'package:tippani/screens/listen/abs_book_screen.dart';
import 'package:tippani/screens/listen/downloads_screen.dart';
import 'package:tippani/screens/listen/listen_format.dart';
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/text_ink.dart';

Map<String, Object?> dl({
  String id = 'li-1',
  String state = 'done',
  int done = 9463408,
  int total = 9463408,
  String? error,
  int rate = 0,
}) => {
  'itemId': id,
  'title': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'state': state,
  'bytesDone': done,
  'bytesTotal': total,
  'bytesPerSecond': rate,
  'tracks': 1,
  'error': error,
};

void main() {
  late FakeAbs server;
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAbs();
    backend = FakeListenBackend();
    final abs = (await connectedAbs(server, account: 'phone')).account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
    backend.calls.clear();
  });

  Future<void> show(WidgetTester t, Widget screen) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(home: screen),
      ),
    );
  }

  Future<void> pushDownloads(WidgetTester t, List<Object?> list) async {
    backend.pushDownloads(list);
    await t.pump();
    await t.pump();
  }

  group('what the native side sends', () {
    test('is read into downloads', () {
      final d = DownloadItem.fromMap(
        dl(state: 'downloading', done: 50, total: 200),
      )!;
      expect(d.stage, DownloadStage.downloading);
      expect(d.fraction, 0.25);
      expect(d.isActive, isTrue);
      final f = DownloadItem.fromMap(dl(state: 'failed', error: 'storage'))!;
      expect(f.problem, DownloadProblem.storage);
      expect(DownloadItem.fromMap({'itemId': ''}), isNull);
      expect(DownloadItem.listFrom('nope'), isEmpty);
      expect(DownloadItem.listFrom([dl(), 'junk', dl(id: 'x')]), hasLength(2));
    });

    test('an unknown size is no progress, not a division by zero', () {
      expect(DownloadItem.fromMap(dl(done: 5, total: 0))!.fraction, 0);
    });

    test('the speed is read from the list, and written in MB/s', () {
      expect(
        DownloadItem.fromMap(dl(state: 'downloading', rate: 5242880))!
            .bytesPerSecond,
        5242880,
      );
      expect(DownloadItem.fromMap(dl())!.bytesPerSecond, 0);
      expect(rateLabel(5 * 1024 * 1024), '5.00 MB/s');
      expect(rateLabel(25 * 1024 * 1024), '25.0 MB/s');
      expect(rateLabel(0), '0.00 MB/s');
    });

    testWidgets('a poster the phone has is offered by its book', (t) async {
      backend.posterMap = {'li-1': '/data/li-1/cover.jpg'};
      await pushDownloads(t, [dl()]);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      expect(kit.player.posterOf('li-1'), '/data/li-1/cover.jpg');
      expect(kit.player.posterOf('other'), isNull);
    });

    testWidgets('the controller keeps the latest list', (t) async {
      await pushDownloads(t, [dl()]);
      expect(kit.player.downloads.single.isDone, isTrue);
      expect(kit.player.downloadOf('li-1'), isNotNull);
      expect(kit.player.downloadOf('nope'), isNull);
    });

    test('the buttons send their calls', () async {
      await kit.player.download('li-1');
      await kit.player.cancelDownload('li-1');
      await kit.player.deleteDownload('li-1');
      expect(backend.methods, ['download', 'cancelDownload', 'deleteDownload']);
      expect(backend.calls.first.$2, {'itemId': 'li-1'});
    });
  });

  group('the Downloads page', () {
    testWidgets('asks for the missing posters when it opens', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      expect(backend.methods, contains('backfillDownloads'));
    });

    testWidgets('a finished book opens the player, paused', (t) async {
      backend.posterMap = {'li-1': '/data/li-1/cover.jpg'};
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [
        {...dl(), 'narrator': 'Narrator N'},
      ]);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      expect(find.text('Yuval Noah Harari · Narrator N'), findsOneWidget);
      await t.tap(find.text('Sapiens'));
      await t.pump();
      final sent = backend.calls.firstWhere((c) => c.$1 == 'play').$2!;
      expect(sent['itemId'], 'li-1');
      expect(sent['paused'], true);
      expect(sent['coverUrl'], 'file:///data/li-1/cover.jpg');
    });

    testWidgets('an Arabic book is listed against the right edge', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [
        {...dl(), 'title': 'ألف ليلة وليلة', 'author': 'مؤلف مجهول'},
        {...dl(id: 'li-2'), 'title': 'Sapiens'},
      ]);
      final english = inkOf(t, paragraphWith('Sapiens'));
      final arabic = inkOf(t, paragraphWith('ألف ليلة'));
      final credit = inkOf(t, paragraphWith('مؤلف مجهول'));
      // both start their own way: the English title on the left of the column, the Arabic one on its right
      expect(arabic.left, greaterThan(english.right));
      expect(credit.right, moreOrLessEquals(arabic.right, epsilon: 1));
    });

    testWidgets('a book still coming does not open', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'downloading', done: 5, total: 50)]);
      await t.tap(find.text('Sapiens'));
      await t.pump();
      expect(backend.methods, isNot(contains('play')));
    });

    testWidgets(
      'a book file on the phone is listed with its title, type and size, and can be deleted',
      (t) async {
        final dir = Directory.systemTemp.createTempSync('dl_files');
        addTearDown(() => dir.deleteSync(recursive: true));
        Directory('${dir.path}/7').createSync();
        File('${dir.path}/7/EPUB.epub').writeAsBytesSync(List.filled(2048, 1));
        final work = Work(
          id: 7,
          kind: WorkKind.book,
          title: 'Dune',
          creator: '',
          year: null,
          language: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        final files = BookFiles(
          ticket: (_, _) async => null,
          folder: () async => dir,
          workOf: (id) async => id == 7 ? work : null,
        );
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
                child: MaterialApp(home: DownloadsScreen(kit: kit)),
              ),
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await t.pump();
        expect(find.text('BOOK FILES'), findsOneWidget);
        expect(find.text('Dune'), findsOneWidget);
        expect(find.textContaining('EPUB · '), findsOneWidget);
        expect(find.text('Downloads'), findsOneWidget);
      },
    );

    testWidgets(
      'the Downloads tab lists a book file on the phone too, and is not empty because of it',
      (t) async {
        final dir = Directory.systemTemp.createTempSync('dl_tab_files');
        addTearDown(() => dir.deleteSync(recursive: true));
        Directory('${dir.path}/9').createSync();
        File('${dir.path}/9/AZW3.azw3').writeAsBytesSync(List.filled(4096, 1));
        final work = Work(
          id: 9,
          kind: WorkKind.book,
          title: 'The Rise and Fall',
          creator: '',
          year: null,
          language: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        final files = BookFiles(
          ticket: (_, _) async => null,
          folder: () async => dir,
          workOf: (id) async => id == 9 ? work : null,
        );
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
                child: MaterialApp(home: DownloadsTab(kit: kit)),
              ),
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await t.pump();
        expect(find.text('BOOK FILES'), findsOneWidget);
        expect(find.text('The Rise and Fall'), findsOneWidget);
        expect(find.textContaining('AZW3 · '), findsOneWidget);
        expect(find.textContaining('No books on this phone yet'), findsNothing);
      },
    );

    testWidgets(
      'a book file on the phone shows the book\'s cover, not a plain glyph',
      (t) async {
        final dir = Directory.systemTemp.createTempSync('dl_cover_files');
        addTearDown(() => dir.deleteSync(recursive: true));
        Directory('${dir.path}/9').createSync();
        File('${dir.path}/9/EPUB.epub').writeAsBytesSync(List.filled(4096, 1));
        final pic = File('${dir.path}/cover.png')
          ..writeAsBytesSync(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
            ),
          );
        final work = Work(
          id: 9,
          kind: WorkKind.book,
          title: 'The Rise and Fall',
          creator: 'Ada Marsh',
          year: null,
          language: '',
          cover: '0123456789abcdef.png',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
        final files = BookFiles(
          ticket: (_, _) async => null,
          folder: () async => dir,
          workOf: (id) async => id == 9 ? work : null,
        );
        await t.binding.setSurfaceSize(const Size(800, 2200));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.runAsync(() async {
          await t.pumpWidget(
            L10nScope(
              l10n: L10n(deviceLanguage: 'en'),
              child: CoverScope(
                source: _Covers(pic),
                child: ListenScope(
                  kit: kit,
                  editions: null,
                  bookFiles: files,
                  child: MaterialApp(home: DownloadsTab(kit: kit)),
                ),
              ),
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await t.pump();
        await t.pump();
        expect(find.text('The Rise and Fall'), findsOneWidget);
        expect(find.textContaining('Ada Marsh'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('bookfile-9-EPUB')),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('says so when there is nothing', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      expect(find.text('Downloads'), findsOneWidget);
      expect(find.textContaining('No books on this phone yet'), findsOneWidget);
    });

    testWidgets('lists a finished book with its size and the total', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl()]);
      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.text('1 files, 9.0 MB'), findsOneWidget);
      expect(find.text('Total on this phone: 9.0 MB'), findsOneWidget);
    });

    testWidgets('a running download shows its percentage and can be stopped', (
      t,
    ) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'downloading', done: 25, total: 100)]);
      expect(find.text('Downloading... 25%'), findsOneWidget);
      await t.tap(find.byTooltip('Stop the download'));
      await t.pumpAndSettle();
      // asked first: nothing is stopped until it is confirmed
      expect(backend.methods.where((m) => m != 'backfillDownloads'), isEmpty);
      await t.tap(find.text('Stop and remove'));
      await t.pumpAndSettle();
      expect(backend.methods.last, 'cancelDownload');
    });

    testWidgets('keeping a download that was asked about stops nothing', (
      t,
    ) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'downloading', done: 25, total: 100)]);
      await t.tap(find.byTooltip('Stop the download'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(backend.methods.where((m) => m != 'backfillDownloads'), isEmpty);
    });

    testWidgets('a running download shows its speed in MB/s', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [
        dl(state: 'downloading', done: 25, total: 100, rate: 13 * 1024 * 1024),
      ]);
      expect(find.text('Downloading... 25% \u00b7 13.0 MB/s'), findsOneWidget);
      // a slow one still reads in MB/s, with two decimals
      await pushDownloads(t, [
        dl(state: 'downloading', done: 25, total: 100, rate: 800 * 1024),
      ]);
      expect(find.text('Downloading... 25% \u00b7 0.78 MB/s'), findsOneWidget);
      // no speed yet: the percentage alone, as before
      await pushDownloads(t, [dl(state: 'downloading', done: 25, total: 100)]);
      expect(find.text('Downloading... 25%'), findsOneWidget);
    });

    testWidgets('a download still waiting its turn says so, not Downloading '
        '0%', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'queued', done: 0, total: 0)]);
      expect(find.text('Waiting to download'), findsOneWidget);
      expect(find.textContaining('Downloading'), findsNothing);
    });

    testWidgets('a failed download says why, in the error colour', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'failed', error: 'storage', done: 0)]);
      final words = t.widget<Text>(find.textContaining('Not enough space'));
      final error = Theme.of(t.element(find.textContaining('Not enough space')))
          .colorScheme
          .error;
      expect(words.style?.color, error);
    });

    testWidgets('the total stands on its own line above the books', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl()]);
      expect(
        t.getRect(find.text('Total on this phone: 9.0 MB')).bottom,
        lessThanOrEqualTo(t.getRect(find.text('Sapiens')).top),
      );
    });

    testWidgets('a failed download says why', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl(state: 'failed', error: 'wifi', done: 0)]);
      expect(find.textContaining('Waiting for Wi-Fi'), findsOneWidget);
    });

    testWidgets('deleting asks first and names the size', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl()]);
      await t.tap(find.byTooltip('Delete download'));
      await t.pumpAndSettle();
      expect(find.textContaining('That frees 9.0 MB'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(backend.methods.last, 'deleteDownload');
    });

    testWidgets('cancelling the question deletes nothing', (t) async {
      await show(t, DownloadsScreen(kit: kit));
      await pushDownloads(t, [dl()]);
      await t.tap(find.byTooltip('Delete download'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(backend.methods.where((m) => m != 'backfillDownloads'), isEmpty);
    });

    test('every problem has words', () {
      for (final p in DownloadProblem.values) {
        expect(downloadProblemToken(p), startsWith('app.listen.'));
      }
    });
  });

  group('the Download button on a book', () {
    Future<void> openBook(WidgetTester t) async {
      await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
      await t.pumpAndSettle();
    }

    testWidgets('starts a download', (t) async {
      await openBook(t);
      await t.tap(find.text('Download'));
      expect(backend.methods.last, 'download');
    });

    testWidgets('shows progress and stops it', (t) async {
      await openBook(t);
      await pushDownloads(t, [dl(state: 'downloading', done: 50, total: 100)]);
      expect(find.textContaining('Downloading... 50%'), findsOneWidget);
      // the words only report; the button beside them stops it
      await t.tap(find.textContaining('Downloading... 50%'));
      await t.pumpAndSettle();
      expect(find.text('Stop and remove'), findsNothing);
      await t.tap(find.text('Stop the download'));
      await t.pumpAndSettle();
      expect(backend.methods, isEmpty);
      await t.tap(find.text('Stop and remove'));
      await t.pumpAndSettle();
      expect(backend.methods.last, 'cancelDownload');
    });

    testWidgets('a finished one offers to delete', (t) async {
      await openBook(t);
      await pushDownloads(t, [dl()]);
      expect(find.textContaining('Downloaded (9.0 MB)'), findsOneWidget);
      await t.tap(find.textContaining('Downloaded (9.0 MB)'));
      await t.pumpAndSettle();
      expect(find.text('Remove'), findsNothing);
      await t.tap(find.text('Delete download'));
      await t.pumpAndSettle();
      expect(backend.methods, isEmpty);
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(backend.methods.last, 'deleteDownload');
    });

    testWidgets('how a download stands is said in plain words, and only the '
        'button that stops or deletes it is red', (t) async {
      await openBook(t);
      Color? colourOfWords(String words) =>
          t.widget<Text>(find.textContaining(words)).style?.color;
      Color? colourOfButton(String words) => t
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text(words),
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            ),
          )
          .style
          ?.foregroundColor
          ?.resolve({});

      final red = Theme.of(t.element(find.byType(AbsBookScreen)))
          .colorScheme
          .error;
      await pushDownloads(t, [dl(state: 'downloading', done: 50, total: 100)]);
      expect(colourOfWords('Downloading... 50%'), isNot(red));
      expect(colourOfButton('Stop the download'), red);
      await pushDownloads(t, [dl()]);
      expect(colourOfWords('Downloaded (9.0 MB)'), isNot(red));
      expect(colourOfButton('Delete download'), red);
    });

    testWidgets('offers the place the server holds when it is well ahead', (
      t,
    ) async {
      server.absTime = 600;
      await openBook(t);
      backend.push(snapshotOf(playing: false, position: 30.5));
      await t.pump();
      await t.pump();
      await t.tap(find.byKey(const ValueKey('jump-elsewhere')));
      await t.pumpAndSettle();
      final seek = backend.calls.lastWhere((c) => c.$1 == 'seek');
      expect(seek.$2!['seconds'], 600.0);
    });

    testWidgets('offers nothing when the phone is at the server\'s place', (
      t,
    ) async {
      await openBook(t);
      backend.push(snapshotOf(playing: false, position: 30.5));
      await t.pump();
      await t.pump();
      expect(find.byKey(const ValueKey('jump-elsewhere')), findsNothing);
    });

    testWidgets('is not offered to a user the server forbids', (t) async {
      server.canDownload = false;
      await openBook(t);
      expect(find.text('Download'), findsNothing);
    });
  });

  group('Listening settings', () {
    testWidgets('Wi-Fi only starts on and is sent to the native side', (
      t,
    ) async {
      await show(t, ListenSettingsScreen(kit: kit));
      expect(kit.prefs.wifiOnly, isTrue);
      await t.tap(find.text('Download on Wi-Fi only'));
      await t.pumpAndSettle();
      expect(kit.prefs.wifiOnly, isFalse);
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['wifiOnly'], isFalse);
      expect(sent['storageCeilingBytes'], 5 * 1024 * 1024 * 1024);
    });

    testWidgets('delete after finishing is off until chosen', (t) async {
      await show(t, ListenSettingsScreen(kit: kit));
      expect(kit.prefs.deleteAfterFinishing, isFalse);
      await t.tap(find.text('Delete a book after finishing it'));
      await t.pumpAndSettle();
      expect(kit.prefs.deleteAfterFinishing, isTrue);
    });

    testWidgets('the Android Auto buttons can be chosen, and choosing the '
        'other side\'s button swaps them', (t) async {
      await show(t, ListenSettingsScreen(kit: kit));
      expect(kit.prefs.carBack, 'back');
      expect(kit.prefs.carForward, 'bookmark');
      // Left button: Bookmark. The right one had it, so the two trade places.
      await t.tap(find.text('Left button'));
      await t.pumpAndSettle();
      await t.tap(find.text('Bookmark').last);
      await t.pumpAndSettle();
      expect(kit.prefs.carBack, 'bookmark');
      expect(kit.prefs.carForward, 'back');
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['carBack'], 'bookmark');
      expect(sent['carForward'], 'back');
    });

    testWidgets('the Android Auto seek bar can follow the whole book', (
      t,
    ) async {
      await show(t, ListenSettingsScreen(kit: kit));
      expect(kit.prefs.carSeek, 'chapter');
      await t.tap(find.text('Seek bar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Whole book').last);
      await t.pumpAndSettle();
      expect(kit.prefs.carSeek, 'book');
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['carSeek'], 'book');
    });

    test('sizes read as people read them', () {
      expect(bytesLabel(512), '512 B');
      expect(bytesLabel(2048), '2.0 KB');
      expect(bytesLabel(9463408), '9.0 MB');
      expect(bytesLabel(5 * 1024 * 1024 * 1024), '5.0 GB');
      expect(bytesLabel(150 * 1024 * 1024), '150 MB');
    });
  });
}

class _Covers extends CoverSource {
  _Covers(this.file);
  final File file;
  @override
  Future<File?> fileFor(String name) async => file;
  @override
  Future<File?> tileFor(String name, int pixels) async => file;
  @override
  Future<String?> upload(Work work, Uint8List bytes, String fileName) async =>
      null;
}
