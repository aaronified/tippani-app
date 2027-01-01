import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/dashboard_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/auto_sync.dart';

import '../support/empty_state.dart';
import '../support/fake_anthologies.dart';
import '../support/fake_checks.dart';
import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

// Home's first steps, its imports banner and the boards with nothing on them (issue #320). The reader opens the app,
// and what is checked is what is on the screen and what a press does.

/// A sync that is running until the test ends it.
class _Sync extends ChangeNotifier implements AutoSync {
  bool _running = true;

  @override
  bool get syncing => _running;

  void end() {
    _running = false;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<SettingsStore> _settings() async {
  SharedPreferences.setMockInitialValues({});
  return SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
}

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(412, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _app(
  WidgetTester t,
  MemoryLibrary lib, {
  ImportService? imports,
}) async {
  final store = await _settings();
  final c = AppController(store);
  await c.load();
  _phone(t);
  await t.pumpWidget(
    TippaniApp(
      controller: c,
      harness: Harness.fake(
        store,
        controller: c,
        library: lib,
        quiz: FakeQuiz(),
        imports: imports,
        anthologies: FakeAnthologies(),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('an empty library is offered its first steps: add a quote or '
      'import a file, and no empty counts or quiz', (t) async {
    await _app(t, MemoryLibrary(), imports: FakeImports());

    expect(find.text('Start your library'), findsOneWidget);
    expect(find.textContaining('0 quotes'), findsNothing);
    expect(find.text('Start practice'), findsNothing);
    expect(find.text('Shuffle'), findsNothing);

    await t.tap(find.text('Add a quote'));
    await t.pumpAndSettle();
    expect(find.text('A line from a book'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    await t.tap(find.text('Import a file'));
    await t.pumpAndSettle();
    expect(find.text('Import and checks'), findsOneWidget);
  });

  testWidgets('the first steps go once there is something in the library', (
    t,
  ) async {
    final lib = MemoryLibrary();
    await _app(t, lib);
    expect(find.text('Start your library'), findsOneWidget);
    await lib.addWork(const WorkDraft(title: 'Walden'));
    await t.pumpAndSettle();
    expect(find.text('Start your library'), findsNothing);
    expect(find.text('book · 0 quotes'), findsOneWidget);
  });

  testWidgets('while a sync is bringing the library in, it is not called '
      'empty', (t) async {
    final sync = _Sync();
    _phone(t);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(
            store: MemoryLibrary(),
            quiz: FakeQuiz(),
            controller: AppController(await _settings()),
            picker: const SystemBackupPicker(),
            auto: sync,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Start your library'), findsNothing);
    sync.end();
    await t.pumpAndSettle();
    expect(find.text('Start your library'), findsOneWidget);
  });

  testWidgets('the imports banner is the same on Home and on Import and '
      'checks, and its numbers are written one way', (t) async {
    final imports = FakeImports()
      ..staging = const Staging(
        pending: 1234,
        batches: [],
        works: [],
        quotes: [],
        total: 1234,
      );
    final lib = MemoryLibrary();
    await lib.addQuote(const QuoteDraft(text: 'The only line there is.'));
    await _app(t, lib, imports: imports);

    const words = '1,234 imported quotes wait for your approval';
    // the banner as a reader sees it: its glyph, and what kind of button Review is
    (IconData?, Type) banner() {
      final tile = find.ancestor(
        of: find.text(words),
        matching: find.byType(ListTile),
      );
      final glyph = t.widget<ListTile>(tile).leading! as Icon;
      final button = t.widget(
        find.descendant(
          of: tile,
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      return (glyph.icon, button.runtimeType);
    }

    await t.ensureVisible(find.text(words));
    await t.pumpAndSettle();
    final home = banner();
    await t.tap(find.text('Review'));
    await t.pumpAndSettle();
    expect(find.text('Import and checks'), findsOneWidget);
    expect(banner(), home);
    // the tab beside it writes the number as the banner does
    expect(find.text('1,234'), findsOneWidget);
    expect(find.text('1234'), findsNothing);
  });

  testWidgets('a quote with no tags says nothing about tags', (t) async {
    final lib = MemoryLibrary();
    await lib.addQuote(
      const QuoteDraft(text: 'The only line there is.', favorite: true),
    );
    await _app(t, lib);
    await t.scrollUntilVisible(
      find.text('The only line there is.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No tags'), findsNothing);
  });

  testWidgets('every empty board says so in the same words, at the same '
      'height', (t) async {
    await _app(t, MemoryLibrary());
    // wide, so no title wraps: the test's font is much wider than a phone's
    t.view.physicalSize = const Size(900, 860);
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await t.pumpAndSettle();

    const hint = 'Add one with the button below.';
    final tops = <String, double>{};
    for (final title in [
      'No books yet.',
      'No films, shows or games yet.',
      'No quotes yet.',
      'No anthologies yet.',
    ]) {
      expectEmptyState(t, title, hint: hint);
      // the quotes' top carries a row of filters, so its page has less room; the other three have the same top
      if (title != 'No quotes yet.') {
        tops[title] = t.getRect(find.text(title)).top;
      }
      if (title != 'No anthologies yet.') {
        await t.tap(find.byKey(const ValueKey('board-next')));
        await t.pumpAndSettle();
      }
    }
    expect(tops.values.toSet(), hasLength(1), reason: '$tops');
  });
}
