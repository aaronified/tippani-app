// A work's month and day beside its year (ADR-0158), as a reader meets them: the Add a work form, the edit form and
// the work's page, over the real SQLite store. Setup knows the store's calls; what is checked is what is on screen and
// what the store then holds.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/tools/work_lookup.dart';

import '../lookup/fake_web.dart';
import '../support/work_page_rig.dart' show NoPicker;

/// One Google Books answer, published on [date].
FakeWeb _books(String date) => FakeWeb({
  'googleapis.com': json(
    jsonEncode({
      'items': [
        {
          'id': 'v1',
          'volumeInfo': {
            'title': 'Nausea',
            'authors': ['Sartre'],
            'publishedDate': date,
          },
        },
      ],
    }),
  ),
  'openlibrary.org': json('{"docs":[]}'),
});

/// The phone's own lookup, as a phone with no server has it.
class _Phone implements WorkLookup {
  _Phone(this.web) : _lookups = PhoneLookups(FakeKeys(), client: web.client);
  final FakeWeb web;
  final PhoneLookups _lookups;

  @override
  bool get available => true;

  @override
  Future<List<WorkMatch>> find(
    WorkKind kind,
    String title, {
    String creator = '',
  }) async => [
    for (final h in await _lookups.books(title: title, author: creator))
      WorkMatch(
        title: h.title,
        creator: h.author,
        year: h.publishedYear,
        monthDay: h.publishedMd,
      ),
  ];
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late SqliteLibraryStore lib;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.pumpAndSettle();
  }

  Future<T> real<T>(WidgetTester t, Future<T> Function() run) async =>
      (await t.runAsync(run)) as T;

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(600, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    lib = await real(
      t,
      () =>
          SqliteLibraryStore.open(inMemoryDatabasePath, singleInstance: false),
    );
    addTearDown(() => t.runAsync(lib.close));
  }

  Future<void> show(WidgetTester t, Widget screen) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: screen));
    await settle(t);
  }

  Future<void> press(WidgetTester t, Finder what) async {
    await t.ensureVisible(what);
    await t.pumpAndSettle();
    await t.tap(what);
    await settle(t);
  }

  Finder year() => find.widgetWithText(TextField, 'Year');

  /// The box the work's page opens under its Year.
  Finder pageYear() => find.descendant(
    of: find.byKey(const ValueKey('work-year')),
    matching: find.byType(TextField),
  );

  String yearBox(WidgetTester t) =>
      t.widget<TextField>(year()).controller!.text;

  Future<Work> only(WidgetTester t) async => (await real(t, lib.works)).single;

  Future<Work> add(WidgetTester t, {String monthDay = '', bool mine = false}) =>
      real(
        t,
        () => lib.addWork(
          WorkDraft(
            title: 'Nausea',
            kind: WorkKind.book,
            year: 1938,
            monthDay: monthDay,
            monthDayMine: mine,
          ),
        ),
      );

  Widget page(Work w) =>
      WorkScreen(store: lib, workId: w.id, picker: NoPicker());

  testWidgets('a work is given its first publication day, and its page says it '
      'in words', (t) async {
    await open(t);
    await show(t, WorkFormScreen(store: lib));
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Nausea');
    await t.enterText(year(), '10/11/1938');
    await t.pump();
    await press(t, find.byTooltip('Save'));
    final w = await only(t);
    expect((w.year, w.monthDay, w.monthDayMine), (1938, '11-10', true));
    await show(t, page(w));
    expect(find.text('10 November 1938'), findsOneWidget);
  });

  testWidgets('a year alone is still enough', (t) async {
    await open(t);
    await show(t, WorkFormScreen(store: lib));
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Nausea');
    await t.enterText(year(), '1938');
    await t.pump();
    await press(t, find.byTooltip('Save'));
    final w = await only(t);
    expect((w.year, w.monthDay, w.monthDayMine), (1938, '', false));
  });

  testWidgets('the edit form shows the whole date, and renaming keeps it', (
    t,
  ) async {
    await open(t);
    final w = await add(t, monthDay: '11-10');
    await show(t, WorkFormScreen(store: lib, work: w));
    expect(yearBox(t), '10/11/1938');
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'La Nausée');
    await t.pump();
    await press(t, find.byTooltip('Save'));
    final now = await only(t);
    expect((now.title, now.year, now.monthDay), ('La Nausée', 1938, '11-10'));
    expect(now.monthDayMine, isFalse);
  });

  testWidgets('on the work\'s page the day can be taken out, which is then the '
      'reader\'s own', (t) async {
    await open(t);
    final w = await add(t, monthDay: '11-10');
    await show(t, page(w));
    await press(t, find.byTooltip('Edit Year'));
    expect(t.widget<TextField>(pageYear()).controller!.text, '10/11/1938');
    await t.enterText(pageYear(), '11/1938');
    await t.pump();
    await press(t, find.byTooltip('Save Year'));
    expect(find.text('November 1938'), findsOneWidget);
    final now = await only(t);
    expect((now.year, now.monthDay, now.monthDayMine), (1938, '11', true));
  });

  testWidgets('the wheels on a work start with no month and no day, and take '
      'both', (t) async {
    await open(t);
    final w = await add(t);
    await show(t, page(w));
    await press(t, find.byTooltip('Edit Year'));
    await press(t, find.byTooltip('Pick Year'));
    // Day and Month each stand on "—"
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('—')),
      findsNWidgets(2),
    );
    expect(find.byTooltip('Use 1938'), findsOneWidget);
    Future<void> spin(String name, int rows) async {
      final wheel = find.descendant(
        of: find
            .ancestor(
              of: find.descendant(
                of: find.byType(Dialog),
                matching: find.text(name),
              ),
              matching: find.byType(Column),
            )
            .first,
        matching: find.byType(ListWheelScrollView),
      );
      final extent = t.widget<ListWheelScrollView>(wheel).itemExtent;
      await t.drag(wheel, Offset(0, -rows * extent));
      await t.pumpAndSettle();
    }

    await spin('Month', 11);
    await spin('Day', 10);
    await press(t, find.byTooltip('Use 10 November 1938'));
    await press(t, find.byTooltip('Save Year'));
    expect(find.text('10 November 1938'), findsOneWidget);
    expect((await only(t)).monthDay, '11-10');
  });

  testWidgets('a lookup while adding fills the month and day, which stay the '
      'catalogue\'s own', (t) async {
    await open(t);
    await show(
      t,
      WorkFormScreen(store: lib, lookup: _Phone(_books('1938-04-14'))),
    );
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Nausea');
    await t.pump();
    await press(t, find.text('Look up details'));
    await press(t, find.widgetWithText(ListTile, 'Nausea'));
    expect(yearBox(t), '14/04/1938');
    await press(t, find.byTooltip('Save'));
    final w = await only(t);
    expect((w.year, w.monthDay, w.monthDayMine), (1938, '04-14', false));
  });

  testWidgets('a looked-up day the reader takes out stays out, as theirs', (
    t,
  ) async {
    await open(t);
    await show(
      t,
      WorkFormScreen(store: lib, lookup: _Phone(_books('1938-04-14'))),
    );
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Nausea');
    await t.pump();
    await press(t, find.text('Look up details'));
    await press(t, find.widgetWithText(ListTile, 'Nausea'));
    await t.enterText(year(), '1938');
    await t.pump();
    await press(t, find.byTooltip('Save'));
    final w = await only(t);
    expect((w.monthDay, w.monthDayMine), ('', true));
  });

  testWidgets('looking up again does not put back what the reader cleared', (
    t,
  ) async {
    await open(t);
    final w = await add(t, mine: true);
    await show(
      t,
      WorkFormScreen(store: lib, work: w, lookup: _Phone(_books('1938-04-14'))),
    );
    await press(t, find.text('Look up details'));
    await press(t, find.widgetWithText(ListTile, 'Nausea'));
    expect(yearBox(t), '1938');
  });
}
