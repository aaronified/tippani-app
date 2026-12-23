import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/koreader_service.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import 'fake_server.dart';
import 'memory_library.dart';

class NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

/// A work's page against a fake server over HTTP, with the real services behind it: what the work edit tests
/// press is what a reader presses, and what they check is on the screen or on the wire.
class WorkPageRig {
  WorkPageRig(this.server, this.library, this.workId);
  final FakeServer server;
  final MemoryLibrary library;
  final int workId;

  /// The server's id for the work the page shows.
  static const serverId = 3;

  static Future<WorkPageRig> open(
    WidgetTester tester, {
    WorkKind kind = WorkKind.book,
    Map<String, Object?> record = const {},
    bool synced = true,
    bool paired = true,
    String cover = '',
    String creator = '',
    Widget Function(Widget page)? around,
    List<String> features = const [],
    bool koreader = false,
    String title = 'Walden',
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final route = kind == WorkKind.book ? '/books' : '/movies';
    late FakeServer server;
    final controller = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      server = FakeServer()..features.addAll(features);
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await c.load();
      if (paired) await c.pair('ABCD2345', 'My phone');
      // the app asks the server what it can do when it opens; a page that depends on a feature reads that answer
      if (paired && features.isNotEmpty) await c.refresh();
      return c;
    }))!;
    server.seed(route, {'title': title, ...record}, id: serverId);
    final lib = MemoryLibrary();
    final w = await lib.addWork(
      WorkDraft(title: title, kind: kind, creator: creator),
    );
    if (synced) await lib.setWorkServerId(w.id, serverId);
    if (cover.isNotEmpty) await lib.setWorkCover(w.id, cover);
    Widget page = MaterialApp(
      theme: theme,
      home: WorkScreen(store: lib, workId: w.id, picker: NoPicker()),
    );
    page = WorkEditScope(service: PairedWorkEdit(controller), child: page);
    page = DetailsScope(source: PairedWorkDetails(controller), child: page);
    if (koreader) {
      page = KoreaderScope(service: PairedKoreader(controller), child: page);
    }
    if (around != null) page = around(page);
    await tester.pumpWidget(page);
    await tester.pumpAndSettle();
    return WorkPageRig(server, lib, w.id);
  }

  /// Scrolls the page to the button named [item] and presses it. What the ⋮ menu held now lives on the page.
  static Future<void> menu(WidgetTester tester, String item) async {
    await press(tester, item);
  }

  /// The work page's own scrolling list (a library may be standing behind it).
  static Finder get pageScroll => find
      .descendant(
        of: find.byType(WorkScreen),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Presses "Show empty fields" at the foot of Details, where several of them are folded behind it.
  static Future<void> showEmptyFields(WidgetTester t) async {
    final row = find.byKey(const ValueKey('work-empty-fields'));
    await t.scrollUntilVisible(row, 200, scrollable: pageScroll);
    await t.ensureVisible(row);
    await t.pumpAndSettle();
    await t.tap(row);
    await t.pumpAndSettle();
  }

  static const _cover = 'Choose a cover';

  /// Whether the button named [item] is built after scrolling the page down to it. The cover is not a button: it is
  /// the picture itself, which opens full screen with Change on it.
  static Future<bool> offers(WidgetTester tester, String item) async {
    if (item == _cover) {
      return find.byKey(const ValueKey('work-cover')).evaluate().isNotEmpty;
    }
    final button = _button(item);
    try {
      await tester.scrollUntilVisible(
        button,
        200,
        scrollable: pageScroll,
        maxScrolls: 30,
      );
    } on Object {
      return false;
    }
    return true;
  }

  static Finder _button(String item) => find.byWidgetPredicate(
    (w) =>
        (w is OutlinedButton || w is TextButton) &&
        find
            .descendant(of: find.byWidget(w), matching: find.text(item))
            .evaluate()
            .isNotEmpty,
  );

  static Future<void> press(WidgetTester tester, String item) async {
    if (item == _cover) {
      await tester.tap(find.byKey(const ValueKey('work-cover')));
      await tester.pumpAndSettle();
      final change = find.text('Change');
      if (change.evaluate().isNotEmpty) {
        await tester.tap(change);
        await tester.pumpAndSettle();
      }
      return;
    }
    final button = _button(item);
    await tester.scrollUntilVisible(button, 200, scrollable: pageScroll);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }
}
