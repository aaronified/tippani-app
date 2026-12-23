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

/// SORTING A SHELF BY SERIES ORDER, MERGING TWO SERIES, AND SETTING SERIES FOR A SELECTION. It knows what is on the screen,
/// what the reader presses and picks, and what the library and the server hold afterwards.
void main() {
  late MemoryLibrary lib;
  late _Edit edit;
  var id = 0;

  Future<void> book(String title, String? series) async {
    final w = await lib.addWork(WorkDraft(title: title));
    await lib.setWorkServerId(w.id, ++id);
    if (series != null) {
      await lib.setWorkDetails(w.id, w.details.copyWith(series: series));
    }
  }

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    lib = MemoryLibrary();
    edit = _Edit();
    id = 0;
    await book('Zed', 'Mythos #2');
    await book('Alpha', 'Mythos #10');
    await book('Beta', 'Mythos #1');
    await book('Gamma', 'The Mythos #3');
    await book('Solo', null);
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
  }

  double top(WidgetTester t, String title) => t.getTopLeft(find.text(title)).dy;

  testWidgets('Series order puts a series in its numbered order, not by '
      'title, and books in no series last', (t) async {
    await open(t);
    await t.tap(find.byKey(const ValueKey('works-sort')));
    await t.pumpAndSettle();
    await t.tap(find.text('Series order'));
    await t.pumpAndSettle();
    final order = ['Beta', 'Zed', 'Alpha', 'Gamma', 'Solo'];
    for (var i = 0; i + 1 < order.length; i++) {
      expect(
        top(t, order[i]) < top(t, order[i + 1]),
        isTrue,
        reason: '${order[i]} comes before ${order[i + 1]}',
      );
    }
  });

  testWidgets('merging a series moves its books into the other, keeping '
      'their numbers', (t) async {
    await open(t);
    await t.tap(find.byKey(const ValueKey('works-group')));
    await t.pumpAndSettle();
    await t.tap(find.text('Series').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('series-merge-The Mythos')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('series-merge-into-Mythos')));
    await t.pumpAndSettle();
    expect(find.text('1 books moved into Mythos.'), findsOneWidget);
    expect(edit.sent, ['Gamma -> Mythos #3']);
    final by = {for (final w in await lib.works()) w.title: w.details.series};
    expect(by['Gamma'], 'Mythos #3');
    expect(by['Zed'], 'Mythos #2');
  });

  testWidgets('Set one field offers Series and Series #, which number the '
      'selected books from the number given', (t) async {
    await open(t);
    await t.longPress(find.text('Beta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zed'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Set one field…'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('bulk-field-series-no')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '5');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Set'));
    await t.pumpAndSettle();
    final by = {for (final w in await lib.works()) w.title: w.details.series};
    expect({by['Beta'], by['Zed']}, {'Mythos #5', 'Mythos #6'});
    expect(edit.sent.length, 2);
  });

  testWidgets('Set one field > Series renames the series of the selected '
      'books and leaves their numbers', (t) async {
    await open(t);
    await t.longPress(find.text('Beta'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Set one field…'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('bulk-field-series')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Cosmos');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Set'));
    await t.pumpAndSettle();
    final by = {for (final w in await lib.works()) w.title: w.details.series};
    expect(by['Beta'], 'Cosmos #1');
    expect(edit.sent, ['Beta -> Cosmos #1']);
  });
}
