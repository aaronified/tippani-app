import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/dictionary/dictionary_service.dart';
import 'package:tippani/dictionary/pack_downloads.dart';
import 'package:tippani/dictionary/saved_words.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/fake_admin.dart';
import '../support/fake_checks.dart';
import '../support/fake_console.dart';
import '../support/fake_metadata.dart';
import '../support/fake_quiz.dart';
import '../support/fake_server.dart';
import '../support/fake_sources.dart';
import '../support/fake_tools.dart';
import '../support/memory_library.dart';

// ONE NAME PER DESTINATION (ADR-0166). A reader presses a row in Settings and reads the name at the top of the page
// that opens: the two are the same words. This knows the Settings tab, the pages' names, the rows on them and the
// title in the bar of what each opens. Its setup pairs the phone with the stand-in server as an administrator.

/// Rows that open a part of a larger page, whose bar names the whole: the row's own name is on that page as the tab
/// it opens on, or as the heading of what it does.
const _parts = {
  // tabs of Import and checks
  'Duplicates': 'Import and checks',
  'Checks': 'Import and checks',
  'Import a file': 'Import and checks',
  // the two halves of one page
  'This phone': 'Backup and restore',
  'Restore': 'Backup and restore',
};

/// Rows whose page still has another name, because a line of an older test holds each name where it is: the owner is
/// asked about those lines (ADR-0166).
const _waiting = {
  'Waiting for approval': 'Pending import',
  'E-readers': 'KOReader and Readest',
  'This phone’s log': 'App log',
};

const _pages = [
  <String>[],
  ['Library tools'],
  ['Listening'],
  ['Reading & review'],
  ['Look & language'],
  ['Connections'],
  ['Connections', 'Server and sync'],
  ['Account & alerts'],
  ['Backup, updates & help'],
  ['Server admin'],
];

void main() {
  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(600, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer(admin: true)
      ..features.addAll(['koreader-setup', 'koreader-shelf', 'abs-gateway']);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await c.refresh();
    // the app's own dictionary, as main() sets it: Settings opens Dictionaries with no service of its own
    DictionaryService.instance ??= DictionaryService(
      downloads: PackDownloads(
        folder: () async =>
            Directory('${Directory.systemTemp.path}/names-packs'),
      ),
      allowLive: false,
    );
    SavedWords.instance ??= SavedWords(
      file: () async => File('${Directory.systemTemp.path}/names-saved.json'),
    );
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          koreader: PairedKoreader(c),
          admin: FakeAdmin(),
          imports: FakeImports(),
          checks: FakeChecks(),
          metadata: FakeMetadata(),
          sources: FakeSources(),
          tools: FakeTools(),
          quiz: FakeQuiz(),
          peopleConsole: FakeConsole(),
          account: PairedAccount(c),
          prefs: PairedPreferences(c, store),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  /// Lets the page come to rest; a page that shows a spinner while it waits on the server never does, and is read as
  /// it stands.
  Future<void> settle(WidgetTester t) async {
    try {
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );
    } on FlutterError {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<bool> pressText(WidgetTester t, String text) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) return false;
    await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
    await settle(t);
    await t.tap(f.first, warnIfMissed: false);
    await settle(t);
    return true;
  }

  int pagesUp() => find.byType(Scaffold, skipOffstage: false).evaluate().length;

  /// The name in the bar of the page in front.
  String? barTitle(WidgetTester t) {
    final bars = find.byType(ShellAppBar).evaluate();
    if (bars.isEmpty) return null;
    final title = (bars.last.widget as ShellAppBar).title;
    return title is Text ? title.data : null;
  }

  testWidgets('a Settings row and the page it opens have the same name', (
    t,
  ) async {
    await open(t);
    final wrong = <String>[];
    var opened = 0;
    for (final path in _pages) {
      await t.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await settle(t);
      var depth = 0;
      for (final name in path) {
        final before = pagesUp();
        if (!await pressText(t, name) || pagesUp() == before) break;
        depth++;
      }
      if (depth < path.length) {
        for (var i = 0; i < depth; i++) {
          await t.binding.handlePopRoute();
          await settle(t);
        }
        continue;
      }
      final names = <String>[
        for (final e in find.byType(ListTile).evaluate())
          if ((e.widget as ListTile).title is Text &&
              (e.widget as ListTile).enabled &&
              find
                  .descendant(
                    of: find.byElementPredicate((x) => x == e),
                    matching: find.byIcon(Ti.chevronRight),
                  )
                  .evaluate()
                  .isNotEmpty)
            ((e.widget as ListTile).title! as Text).data!,
      ];
      for (final row in names) {
        final before = pagesUp();
        if (!await pressText(t, row)) continue;
        if (pagesUp() <= before) continue;
        opened++;
        final title = barTitle(t);
        // the card at the top names the server by its address
        if (row.startsWith('http')) {
          await t.binding.handlePopRoute();
          await settle(t);
          continue;
        }
        final want = _parts[row] ?? _waiting[row] ?? row;
        if (title != null && title != want) {
          wrong.add('${path.join(' > ')} > "$row" opens "$title"');
        }
        await t.binding.handlePopRoute();
        await settle(t);
      }
      for (var i = 0; i < depth; i++) {
        await t.binding.handlePopRoute();
        await settle(t);
      }
    }
    expect(opened, greaterThan(25), reason: 'the rows were pressed');
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}
