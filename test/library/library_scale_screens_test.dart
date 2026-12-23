// The screens over a library bigger than one page: every quote is shown and counted, a work's sheet counts all of
// its quotes, a quick typist runs one search, a bulk write is one reload, and a tab is not built until it is opened.
//
// Knows one thing besides the screen: MemoryLibrary's `reads`, the names of the library calls the screens made,
// because "how many times did the screen read the library" has nothing on the screen to show it until the library
// is big enough to make the reader wait, which a widget test cannot be.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/screens/settings_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// 250 quotes on the Quotes board, "line 249" the newest and "line 0" the oldest.
Future<MemoryLibrary> _board(WidgetTester tester, {int n = 250}) async {
  _tall(tester);
  final lib = MemoryLibrary();
  for (var i = 0; i < n; i++) {
    await lib.addQuote(
      QuoteDraft(
        text: 'line $i',
        notedAt: DateTime.utc(2020).add(Duration(days: i)),
      ),
    );
  }
  await tester.pumpWidget(
    MaterialApp(
      home: LibraryScreen(
        store: lib,
        picker: _Picker(),
        section: LibrarySection.quotes,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return lib;
}

/// The page's own list, the one that runs down the screen: the floating top over it holds rows that run sideways.
final _pageList = find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .last;

Future<void> _scrollTo(WidgetTester tester, String text) =>
    tester.scrollUntilVisible(
      find.text(text),
      400,
      scrollable: _pageList,
      maxScrolls: 400,
    );

int _count(MemoryLibrary lib, String call) =>
    lib.reads.where((r) => r == call).length;

void main() {
  group('more than two hundred quotes', () {
    testWidgets('the Quotes board scrolls down to the oldest of them', (
      tester,
    ) async {
      await _board(tester);
      expect(find.text('line 249'), findsOneWidget);
      await _scrollTo(tester, 'line 0');
      expect(find.text('line 0'), findsOneWidget);
    });

    testWidgets('Select all selects every one, not the ones read so far', (
      tester,
    ) async {
      await _board(tester);
      await tester.longPress(find.text('line 249'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('250 selected'), findsOneWidget);
    });

    testWidgets('a search that matches all of them finds the oldest too', (
      tester,
    ) async {
      final lib = await _board(tester);
      await lib.addQuote(const QuoteDraft(text: 'something else'));
      await tester.enterText(find.byType(TextField).first, 'line');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('something else'), findsNothing);
      await _scrollTo(tester, 'line 0');
      expect(find.text('line 0'), findsOneWidget);
      await tester.longPress(find.text('line 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('250 selected'), findsOneWidget);
    });

    testWidgets(
      'a work\'s page counts every quote, chapter and favourite in it',
      (tester) async {
        _tall(tester);
        final lib = MemoryLibrary();
        final w = await lib.addWork(const WorkDraft(title: 'Walden'));
        for (var i = 0; i < 250; i++) {
          await lib.addQuote(
            QuoteDraft(
              text: 'page $i',
              workId: w.id,
              chapter: 'Chapter ${i ~/ 10}',
              // the favourites are the OLDEST thirty, which a first page of the newest would never reach
              favorite: i < 30,
              notedAt: DateTime.utc(2020).add(Duration(days: i)),
            ),
          );
        }
        await tester.pumpWidget(
          MaterialApp(
            home: WorkScreen(store: lib, workId: w.id, picker: _Picker()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Read 250 quotes'), findsOneWidget);
        expect(find.text('25 chapters'), findsOneWidget);
        expect(find.text('30 favourites'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'a work with five thousand quotes opens, folds, scrolls to its oldest and selects them all',
    (tester) async {
      _tall(tester);
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Clarissa'));
      for (var i = 0; i < 5000; i++) {
        await lib.addQuote(
          QuoteDraft(
            text: 'letter $i',
            workId: w.id,
            chapter: 'Volume ${(i ~/ 1000) + 1}',
            notedAt: DateTime.utc(2000).add(Duration(hours: i)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: WorkScreen(store: lib, workId: w.id, picker: _Picker()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Read 5,000 quotes'), findsOneWidget);
      expect(find.text('5 chapters'), findsOneWidget);
      // in reading order the first letter is first; its volume folds away and the next begins
      await _scrollTo(tester, 'letter 0');
      await tester.tap(find.text('Volume 1'));
      await tester.pumpAndSettle();
      expect(find.text('letter 0'), findsNothing);
      await _scrollTo(tester, 'letter 1000');
      expect(find.text('letter 1000'), findsOneWidget);
      // the last of them is there to be reached, and a selection made there takes all five thousand
      await tester.scrollUntilVisible(
        find.text('letter 4999'),
        1500,
        scrollable: _pageList,
        maxScrolls: 1000,
      );
      await tester.longPress(find.text('letter 4999'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('5,000 selected'), findsOneWidget);
    },
  );

  testWidgets('typing a word quickly searches once, when the typing stops', (
    tester,
  ) async {
    final lib = await _board(tester, n: 5);
    final before = _count(lib, 'quotes');
    final box = find.byType(TextField).first;
    for (final typed in ['l', 'li', 'lin', 'line', 'line 3']) {
      await tester.enterText(box, typed);
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    // the quote, and the words in the box
    expect(find.text('line 3'), findsNWidgets(2));
    expect(find.text('line 4'), findsNothing);
    expect(find.text('line 2'), findsNothing);
    expect(_count(lib, 'quotes') - before, 1);
  });

  testWidgets(
    'five hundred works written at once are one reload, not five hundred',
    (tester) async {
      _tall(tester);
      final lib = MemoryLibrary();
      await tester.pumpWidget(
        MaterialApp(
          home: LibraryScreen(
            store: lib,
            picker: _Picker(),
            section: LibrarySection.books,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = _count(lib, 'worksIndex');
      await tester.runAsync(
        () => lib.bulk(() async {
          for (var i = 0; i < 500; i++) {
            await lib.addWork(
              WorkDraft(title: 'Book ${i.toString().padLeft(3, '0')}'),
            );
          }
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Book 000'), findsOneWidget);
      expect(_count(lib, 'worksIndex') - before, 1);
    },
  );

  testWidgets(
    'the Library counts its books and the Catalogue its titles, as Home does',
    (tester) async {
      _tall(tester);
      final lib = MemoryLibrary();
      await tester.runAsync(() async {
        for (final t in ['Dune', 'Emma', 'Ulysses']) {
          await lib.addWork(WorkDraft(title: t));
        }
        for (final t in ['Alien', 'Heat']) {
          await lib.addWork(WorkDraft(title: t, kind: WorkKind.film));
        }
      });
      Future<void> page(LibrarySection section) async {
        await tester.pumpWidget(
          MaterialApp(
            home: LibraryScreen(
              key: ValueKey(section),
              store: lib,
              picker: _Picker(),
              section: section,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await page(LibrarySection.books);
      expect(find.text('3 books'), findsOneWidget);
      expect(find.textContaining('works'), findsNothing);
      await page(LibrarySection.catalogue);
      expect(find.text('2 titles'), findsOneWidget);
      expect(find.textContaining('works'), findsNothing);
    },
  );

  testWidgets(
    'twenty changes arriving one after another are read at most twice',
    (tester) async {
      final lib = await _board(tester, n: 5);
      final before = _count(lib, 'quotes');
      // a sync writing row by row outside a bulk: each write is a notice, all before the screen's read answers
      await Future.wait([
        for (var i = 0; i < 20; i++)
          lib.addQuote(QuoteDraft(text: 'synced $i')),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('synced 19'), findsOneWidget);
      expect(_count(lib, 'quotes') - before, lessThanOrEqualTo(2));
    },
  );

  testWidgets('a tab or a board never opened is not built and reads nothing', (
    tester,
  ) async {
    _tall(tester);
    SharedPreferences.setMockInitialValues({});
    final lib = MemoryLibrary();
    await lib.addWork(const WorkDraft(title: 'Walden'));
    await lib.addQuote(const QuoteDraft(text: 'A stitch in time.'));
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await tester.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(store, controller: c, library: lib),
      ),
    );
    await tester.pumpAndSettle();
    // the app opens on the Library board: the boards beside it and the tabs below wait to be reached
    expect(find.byType(LibraryScreen, skipOffstage: false), findsOneWidget);
    expect(find.text('A stitch in time.', skipOffstage: false), findsNothing);
    expect(find.byType(SettingsScreen, skipOffstage: false), findsNothing);
    final quoteReads = _count(lib, 'quotes');
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('board-next')));
      await tester.pumpAndSettle();
    }
    expect(find.text('A stitch in time.'), findsOneWidget);
    expect(_count(lib, 'quotes'), greaterThan(quoteReads));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });
}
