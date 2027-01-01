import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/series_put.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

class _Edit implements WorkEditService {
  final sent = <String>[];

  @override
  bool get available => true;

  @override
  Future<void> setSeries(Work work, String name, double index) async =>
      sent.add('${work.title} -> $name #${index.toInt()}');

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// ADDING TO A SERIES FROM ITS HEADING (ADR-0107). It knows what is on the screen, what the reader presses and types, and what
/// the library and the server were told; its setup puts the Library in Series grouping and names the books.
void main() {
  late MemoryLibrary lib;
  late _Edit edit;

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    lib = MemoryLibrary();
    edit = _Edit();
    final one = await lib.addWork(const WorkDraft(title: 'Mythos One'));
    await lib.setWorkDetails(one.id, one.details.copyWith(series: 'Mythos #1'));
    final two = await lib.addWork(
      const WorkDraft(title: 'Mythos Two', creator: 'Stephen Fry'),
    );
    await lib.setWorkServerId(two.id, 2);
    await lib.addWork(const WorkDraft(title: 'Walden', creator: 'Thoreau'));
    await t.pumpWidget(
      MaterialApp(
        home: WorkEditScope(
          service: edit,
          child: LibraryScreen(
            store: lib,
            picker: _Picker(),
            section: LibrarySection.books,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('works-group')));
    await t.pumpAndSettle();
    await t.tap(find.text('Series').last);
    await t.pumpAndSettle();
  }

  testWidgets('a book found in the library goes into the series at once', (
    t,
  ) async {
    await open(t);
    await t.tap(find.byTooltip('Add books to this series'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'mythos two');
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Walden'),
      ),
      findsNothing,
    );
    await t.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Mythos Two'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Mythos Two is now in Mythos.'), findsOneWidget);
    expect(edit.sent, ['Mythos Two -> Mythos #2']);
    final by = {for (final w in await lib.works()) w.title: w.details.series};
    expect(by['Mythos Two'], 'Mythos #2');
  });

  testWidgets('words the library does not match offer the online search, '
      'which opens the add form on that title', (t) async {
    await open(t);
    await t.tap(find.byTooltip('Add books to this series'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Zzyzx Road');
    await t.pumpAndSettle();
    await t.tap(find.text('Search online for “Zzyzx Road”'));
    await t.pumpAndSettle();
    expect(find.text('Add a work'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Zzyzx Road'), findsOneWidget);
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    // not on the server yet: the series waits, and is on the phone's copy at once
    final book = (await lib.works()).firstWhere((w) => w.title == 'Zzyzx Road');
    expect(book.details.series, 'Mythos #2');
    expect(edit.sent, isEmpty);
    expect((await PendingSeries.load())[book.id], ('Mythos', 2.0));
  });

  testWidgets('a waiting series is sent once the book has a server id', (
    t,
  ) async {
    await open(t);
    final w = await lib.addWork(const WorkDraft(title: 'Later'));
    await putInSeries(lib, edit, w, 'Mythos', 3);
    expect(edit.sent, isEmpty);
    expect(await flushPendingSeries(lib, edit), 0);
    await lib.setWorkServerId(w.id, 77);
    expect(await flushPendingSeries(lib, edit), 1);
    expect(edit.sent, ['Later -> Mythos #3']);
    expect(await PendingSeries.load(), isEmpty);
  });
}
