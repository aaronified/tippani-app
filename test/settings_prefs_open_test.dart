import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/dictionary/dictionary_service.dart';
import 'package:tippani/dictionary/pack.dart';
import 'package:tippani/dictionary/pack_downloads.dart';
import 'package:tippani/dictionary/saved_words.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';

import 'support/fake_server.dart';
import 'support/memory_library.dart';

void main() {
  for (final (page, row) in [
    ('Look & language', 'Typeface by language'),
    ('Reading & review', 'Dictionaries'),
    ('Reading & review', 'Saved words'),
    ('Look & language', 'Quote colours'),
  ]) {
    testWidgets('Settings > $page > $row opens its page', (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // the app sets these two up when it starts; a fake harness does not
      final tmp = Directory.systemTemp.createTempSync('prefs');
      addTearDown(() => tmp.deleteSync(recursive: true));
      DictionaryService.instance = DictionaryService(
        downloads: PackDownloads(
          folder: () async => Directory('${tmp.path}/p'),
          client: () => MockClient((_) async => http.Response('', 404)),
        ),
        bundledEnglish: DirectoryPackSource(Directory('assets/dictionary/en')),
        allowLive: false,
      );
      SavedWords.instance = SavedWords(
        file: () async => File('${tmp.path}/s.json'),
      );
      addTearDown(() {
        DictionaryService.instance = null;
        SavedWords.instance = null;
      });
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      final server = FakeServer();
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store, clientFactory: server.factory);
      await c.load();
      await c.pair('ABCD2345', 'My phone');
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(
            store,
            controller: c,
            library: MemoryLibrary(),
            prefs: PairedPreferences(c, store),
            account: PairedAccount(c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(page));
      await tester.pumpAndSettle();
      await tester.tap(find.text(row));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byType(BackButton), findsOneWidget);
    });
  }

  testWidgets(
    'a paired phone whose server sent no materials is told why, not told to pair',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      final server = FakeServer();
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store, clientFactory: server.factory);
      await c.load();
      await c.pair('ABCD2345', 'My phone');
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(
            store,
            controller: c,
            library: MemoryLibrary(),
            prefs: PairedPreferences(c, store),
            account: PairedAccount(c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Look & language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Surfaces and light'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pair this phone'), findsNothing);
      expect(
        find.textContaining('Your server has not sent any materials yet'),
        findsOneWidget,
      );
    },
  );
}
