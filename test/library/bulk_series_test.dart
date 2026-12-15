import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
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

/// THE READER SEARCHES THE LIBRARY, SELECTS WHAT IT FOUND, AND PUTS IT IN A SERIES. It knows what is on the screen, what
/// the reader presses, and what the server was told and the library keeps afterwards.
void main() {
  testWidgets('books found by a search go into a series, numbered after the '
      'ones already there', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lib = MemoryLibrary();
    await lib.addWork(const WorkDraft(title: 'Walden'));
    final first = await lib.addWork(const WorkDraft(title: 'Old Mythos One'));
    await lib.setWorkDetails(
      first.id,
      first.details.copyWith(series: 'Mythos #2'),
    );
    final three = await lib.addWork(const WorkDraft(title: 'Mythos Three'));
    final four = await lib.addWork(const WorkDraft(title: 'Mythos Four'));
    await lib.setWorkServerId(three.id, 3);
    await lib.setWorkServerId(four.id, 4);
    final edit = _Edit();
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
    await t.longPress(find.text('Mythos Three'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mythos Four'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Add to a series…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Mythos');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Add'));
    await t.pumpAndSettle();
    expect(edit.sent.map((e) => e.split(' -> ').last).toSet(), {
      'Mythos #3',
      'Mythos #4',
    });
    final by = {for (final w in await lib.works()) w.title: w.details.series};
    expect({by['Mythos Three'], by['Mythos Four']}, {'Mythos #3', 'Mythos #4'});
    expect(by['Walden'], '');
    expect(find.text('2 added to the series.'), findsOneWidget);
  });
}
