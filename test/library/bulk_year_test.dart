import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_screen.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

/// SET ONE FIELD > YEAR ON A SELECTION, where one of the works had its year as a guess (ADR-0116). It knows what is on
/// the shelf, what the reader presses and types, and the year and its circa the library holds afterwards.
void main() {
  late MemoryLibrary lib;

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    lib = MemoryLibrary();
    await lib.addWork(
      const WorkDraft(title: 'Republic', year: 375, yearCirca: true),
    );
    await lib.addWork(const WorkDraft(title: 'Symposium', year: 385));
    await t.pumpWidget(
      MaterialApp(
        home: LibraryScreen(
          store: lib,
          picker: _Picker(),
          section: LibrarySection.books,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> setYear(WidgetTester t, String year) async {
    await t.longPress(find.text('Republic'));
    await t.pumpAndSettle();
    await t.tap(find.text('Symposium'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Set one field…'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, 'Year').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, year);
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Set'));
    await t.pumpAndSettle();
  }

  testWidgets('a year set on many is exact on all of them: the guess it '
      'replaced is not kept', (t) async {
    await open(t);
    expect(find.textContaining('c. 375'), findsOneWidget);

    await setYear(t, '380');

    final by = {for (final w in await lib.works()) w.title: w};
    expect(by['Republic']!.year, 380);
    expect(by['Republic']!.yearCirca, isFalse);
    expect(by['Symposium']!.year, 380);
    expect(by['Symposium']!.yearCirca, isFalse);
    expect(find.textContaining('c. '), findsNothing);
  });

  testWidgets('setting the same number a guess already had makes it exact, '
      'and counts as a change', (t) async {
    await open(t);

    await setYear(t, '375');

    final republic = (await lib.works()).firstWhere(
      (w) => w.title == 'Republic',
    );
    expect(republic.year, 375);
    expect(republic.yearCirca, isFalse);
    expect(find.textContaining('c. 375'), findsNothing);
    expect(find.textContaining('2 changed'), findsOneWidget);
  });
}
