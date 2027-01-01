import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/admin_folders_screen.dart';
import 'package:tippani/screens/admin_users_screen.dart';
import 'package:tippani/screens/boards_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/tags_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/theme/material_surface.dart';

import '../support/fake_admin.dart';
import '../support/fake_checks.dart';
import '../support/fake_console.dart';
import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

// What floats over a page must leave the page's words and buttons to be read and pressed. This knows the screen: what
// is drawn, where, and the words on it.

class _NoPicker implements BackupPicker {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Tags implements TagService {
  @override
  bool get available => true;

  @override
  Future<List<ServerTag>> list() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late MemoryLibrary lib;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
  });

  Future<void> open(WidgetTester t, Size size, double scale) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          quiz: FakeQuiz(),
          imports: FakeImports()
            ..staging = const Staging(
              pending: 1234,
              batches: [],
              works: [],
              quotes: [],
              total: 1234,
            ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  /// The circle as it is drawn; the box a finger may press is larger.
  Rect circle(WidgetTester t) => t.getRect(
    find
        .descendant(
          of: find.byType(FloatingActionButton).hitTestable(),
          matching: find.byType(Material),
        )
        .first,
  );

  for (final (size, scale) in [
    (const Size(412, 860), 1.0),
    (const Size(412, 860), 1.5),
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 1.5),
  ]) {
    testWidgets(
      'Home\'s add button never stands over Review on the waiting imports '
      '(${size.width.round()}x${size.height.round()}, text $scale)',
      (t) async {
        await open(t, size, scale);
        // large text puts the card further down the page than the first screenful
        await t.scrollUntilVisible(
          find.text('Review'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        final review = t.getRect(find.text('Review'));
        // beside it and not merely above or below: then no place the page is scrolled to hides the word
        expect(circle(t).left, greaterThanOrEqualTo(review.right));
      },
    );
  }

  testWidgets(
    'the add button is a small round one that says its words to a screen reader',
    (t) async {
      await open(t, const Size(412, 860), 1);
      expect(find.byTooltip('Add a quote'), findsOneWidget);
      // no words on the button itself (an empty library's first steps word their own)
      expect(
        find.descendant(
          of: find.byType(FloatingActionButton),
          matching: find.text('Add a quote'),
        ),
        findsNothing,
      );
      expect(circle(t).width, circle(t).height);
      expect(circle(t).width, lessThanOrEqualTo(48));
      // a finger still has 48 to press
      final box = t.getSize(find.byType(FloatingActionButton).hitTestable());
      expect(box.shortestSide, greaterThanOrEqualTo(48));
    },
  );

  testWidgets('at twice the text size the plus stays inside its circle', (
    t,
  ) async {
    await open(t, const Size(360, 640), 2);
    final plus = t.getRect(
      find.descendant(
        of: find.byType(FloatingActionButton).hitTestable(),
        matching: find.byType(RichText),
      ),
    );
    expect(plus.width, lessThan(circle(t).width));
    expect(plus.height, lessThan(circle(t).height));
  });

  testWidgets('the Library\'s add button stands in the page\'s margin too', (
    t,
  ) async {
    await lib.addWork(const WorkDraft(title: 'Walden'));
    await open(t, const Size(412, 860), 1);
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byTooltip('Add a book'), findsOneWidget);
    expect(circle(t).right, greaterThanOrEqualTo(412 - 8));
  });

  // the lists whose rows carry buttons at their end: Add is in the top bar, with nothing floating over the rows
  for (final (name, words, screen) in <(String, String, Widget Function())>[
    ('Users', 'Add a user', () => AdminUsersScreen(service: FakeAdmin())),
    (
      'Library folders',
      'Add a folder',
      () => AdminFoldersScreen(service: FakeAdmin()),
    ),
    (
      'Tags',
      'New tag',
      () => TagsScreen(
        store: MemoryLibrary(),
        picker: _NoPicker(),
        service: _Tags(),
      ),
    ),
    ('Manage boards', 'New board', () => BoardsScreen(store: MemoryLibrary())),
    (
      'Characters',
      'Add a character',
      () => PeopleConsoleScreen(
        console: FakeConsole(),
        onFilter: (_) {},
        start: 1,
      ),
    ),
  ]) {
    testWidgets(
      '$name: Add is in the top bar and nothing floats over the rows',
      (t) async {
        t.view.physicalSize = const Size(360, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(home: screen()));
        await t.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(
          find.descendant(
            of: find.byType(ShellAppBar),
            matching: find.byTooltip(words),
          ),
          findsOneWidget,
        );
      },
    );
  }
}
