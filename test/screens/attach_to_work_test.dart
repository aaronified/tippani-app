// "Attach to a work" as a reader presses it (ADR-0165): from a standalone quote's menu, its own page and its edit
// form, through the panel of works, to the message that names the work and opens it. The whole app over the library
// in memory, with no server; what is checked is on the screen or read back from the library.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

const words = 'Science is a way of thinking.';
const haunted = 'The Demon-Haunted World';

late MemoryLibrary lib;
late Quote loose;

Future<void> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(440, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = AppController(settings);
  await controller.load();
  lib = MemoryLibrary();
  await lib.addWork(const WorkDraft(title: haunted, creator: 'Carl Sagan'));
  await lib.addWork(
    const WorkDraft(title: 'Contact', kind: WorkKind.film, creator: 'Zemeckis'),
  );
  loose = await lib.addQuote(
    const QuoteDraft(text: words, note: 'mine', chapter: 'Preface'),
  );
  await tester.pumpWidget(
    TippaniApp(
      controller: controller,
      harness: Harness.fake(settings, controller: controller, library: lib),
    ),
  );
  await tester.pumpAndSettle();
  // the standalone quotes are on a board of the Boards tab, past the books and the films
  await tester.tap(find.text('Boards').last);
  await tester.pumpAndSettle();
  for (var i = 0; i < 6 && find.textContaining(words).evaluate().isEmpty; i++) {
    await tester.tap(find.byTooltip('Next board'));
    await tester.pumpAndSettle();
  }
  expect(find.textContaining(words), findsWidgets);
}

Future<void> press(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what.first);
  await tester.pumpAndSettle();
  await tester.tap(what.first);
  await tester.pumpAndSettle();
}

Future<void> openPanelFromMenu(WidgetTester tester) async {
  await press(tester, find.byTooltip('More for this quote'));
  await press(tester, find.text('Attach to a work'));
}

void main() {
  testWidgets(
    'from the menu: search, choose, tick, and open the work it went to',
    (tester) async {
      await open(tester);
      await openPanelFromMenu(tester);
      expect(
        find.text('Anything that does not fit is added to the note.'),
        findsOneWidget,
      );
      expect(find.text('Contact'), findsOneWidget);

      // the tick before a work is chosen moves nothing
      await press(tester, find.byTooltip('Choose a work first'));
      expect((await lib.quote(loose.id))!.workId, isNull);

      await tester.enterText(find.byType(TextField), 'demon');
      await tester.pumpAndSettle();
      expect(find.text('Contact'), findsNothing);

      await press(tester, find.text(haunted));
      await press(tester, find.byTooltip('Attach'));

      expect(find.text('Attached to $haunted'), findsOneWidget);
      await press(tester, find.text('Open'));
      expect(find.textContaining(words), findsWidgets);
      expect((await lib.quote(loose.id))!.note, 'mine Preface');
    },
  );

  testWidgets('the cross leaves the quote as it was', (tester) async {
    await open(tester);
    await openPanelFromMenu(tester);
    await press(tester, find.text(haunted));
    await press(tester, find.byTooltip('Cancel'));

    expect(find.byTooltip('More for this quote'), findsWidgets);
    expect((await lib.quote(loose.id))!.workId, isNull);
    expect(find.textContaining('Attached to'), findsNothing);
  });

  testWidgets(
    'a work that already has the words says so, and nothing changes',
    (tester) async {
      await open(tester);
      final book = (await lib.works()).firstWhere((w) => w.title == haunted);
      await lib.addQuote(QuoteDraft(text: words, workId: book.id));
      await tester.pumpAndSettle();
      final menus = find.byTooltip('More for this quote');
      // the standalone one is the card whose menu offers it
      await press(tester, menus);
      if (find.text('Attach to a work').evaluate().isEmpty) {
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await press(tester, menus.at(1));
      }
      await press(tester, find.text('Attach to a work'));
      await press(tester, find.text(haunted).last);
      await press(tester, find.byTooltip('Attach'));

      expect(
        find.text('$haunted already has this quote. Nothing was changed.'),
        findsOneWidget,
      );
      expect((await lib.quote(loose.id))!.workId, isNull);
      expect((await lib.quote(loose.id))!.note, 'mine');
    },
  );

  testWidgets("from the quote's own page", (tester) async {
    await open(tester);
    await press(tester, find.textContaining(words));
    await press(
      tester,
      find.widgetWithText(OutlinedButton, 'Attach to a work'),
    );
    await press(tester, find.text(haunted));
    await press(tester, find.byTooltip('Attach'));

    expect(find.text('Attached to $haunted'), findsWidgets);
    expect((await lib.quote(loose.id))!.workId, isNotNull);
    // it is a work's quote now, so its page no longer offers it
    expect(
      find.widgetWithText(OutlinedButton, 'Attach to a work'),
      findsNothing,
    );
  });

  testWidgets('from the edit form, keeping what was typed there', (
    tester,
  ) async {
    await open(tester);
    await press(tester, find.byTooltip('More for this quote'));
    await press(tester, find.text('Edit'));
    await tester.enterText(
      find.widgetWithText(TextField, 'mine'),
      'typed here',
    );
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(220, 900), const Offset(0, -900));
    await tester.pumpAndSettle();
    await press(
      tester,
      find.widgetWithText(OutlinedButton, 'Attach to a work'),
    );
    await press(tester, find.text(haunted).last);
    await press(tester, find.byTooltip('Attach'));

    expect(find.text('Attached to $haunted'), findsOneWidget);
    // the form is gone with the standalone quote
    expect(find.text('Delete this quote'), findsNothing);
    expect((await lib.quote(loose.id))!.note, 'typed here Preface');
  });
}
