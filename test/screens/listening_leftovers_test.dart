// What a reader sees of their downloads and of a series (issue #380): one total for everything downloaded, why a
// download failed on the book's page, and "1 book".
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/downloads_tab.dart';
import 'package:tippani/screens/listen/abs_book_screen.dart';
import 'package:tippani/screens/listen/abs_browse_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';

const _mb = 1024 * 1024;

Map<String, Object?> _dl(String state, {String? error}) => {
  'itemId': 'li-1',
  'title': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'state': state,
  'bytesDone': 3 * _mb,
  'bytesTotal': 3 * _mb,
  'tracks': 1,
  'error': error,
};

void main() {
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
  });

  Future<void> show(WidgetTester t, Widget screen, {BookFiles? files}) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          bookFiles: files,
          child: MaterialApp(home: screen),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> downloads(WidgetTester t, List<Object?> list) async {
    backend.pushDownloads(list);
    await t.pump();
    await t.pump();
  }

  testWidgets('the Downloads tab\'s total counts book files too, over both '
      'groups, and is there with book files alone', (t) async {
    final dir = Directory.systemTemp.createTempSync('leftovers');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/7').createSync();
    File('${dir.path}/7/EPUB.epub').writeAsBytesSync(List.filled(2 * _mb, 0));
    final files = BookFiles(
      ticket: (_, _) async => null,
      folder: () async => dir,
    );
    await show(t, DownloadsTab(kit: kit), files: files);
    // the files are read from the disk, one step at a time
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Total on this phone: 2.0 MB'), findsOneWidget);
    await downloads(t, [_dl('done')]);
    final total = find.text('Total on this phone: 5.0 MB');
    expect(total, findsOneWidget);
    expect(
      t.getRect(total).bottom,
      lessThanOrEqualTo(
        t.getRect(find.text('AUDIOBOOKS · AUDIOBOOKSHELF')).top,
      ),
    );
  });

  testWidgets('the book\'s page says why its download failed, and a full phone '
      'leads to the storage limit', (t) async {
    await show(t, AbsBookScreen(kit: kit, itemId: 'li-1'));
    await downloads(t, [_dl('failed', error: 'network')]);
    expect(
      find.textContaining('the server could not be reached'),
      findsOneWidget,
    );
    expect(find.text('Try the download again'), findsOneWidget);
    expect(find.text('Listening settings'), findsNothing);
    await downloads(t, [_dl('failed', error: 'storage')]);
    expect(find.textContaining('Not enough space'), findsOneWidget);
    // one button to try again, not two
    expect(find.text('Try again'), findsNothing);
    await t.tap(find.text('Try the download again'));
    expect(backend.methods.last, 'download');
    await t.tap(find.text('Listening settings'));
    await t.pumpAndSettle();
    expect(find.text('Storage limit').hitTestable(), findsOneWidget);
  });

  testWidgets('a series with one book reads "1 book"', (t) async {
    await show(t, AbsBrowseScreen(kit: kit));
    await t.tap(find.text('Series'));
    await t.pumpAndSettle();
    expect(find.text('1 book'), findsOneWidget);
    expect(find.text('1 books'), findsNothing);
  });
}
