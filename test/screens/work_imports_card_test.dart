import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/imports_waiting_card.dart';
import 'package:tippani/screens/work_screen.dart';

import '../support/fake_checks.dart';
import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

/// A work's page tells the reader when imported quotes are waiting for it, above its quotes, and says nothing when none are.
void main() {
  Future<int> open(WidgetTester t, int pending, List<String> opened) async {
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    await lib.setWorkServerId(w.id, 7);
    await lib.addQuote(QuoteDraft(text: 'Simplify, simplify.', workId: w.id));
    final imports = FakeImports()
      ..staging = Staging(
        pending: pending,
        batches: const [],
        works: [
          if (pending > 0)
            StagedWork(
              id: 1,
              batchId: 1,
              kind: 'book',
              title: 'Walden',
              author: '',
              year: 0,
              quotes: pending,
              targetId: 7,
              targetTitle: 'Walden',
              targetYear: 0,
              ambiguous: false,
              pinned: false,
            ),
        ],
        quotes: const [],
        total: pending,
      );
    await t.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ImportsScope(
          service: imports,
          open: (_) => opened.add('opened'),
          child: MaterialApp(
            home: WorkScreen(store: lib, workId: w.id, picker: _Picker()),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return w.id;
  }

  testWidgets('imports waiting are linked above the quotes', (t) async {
    final opened = <String>[];
    await open(t, 3, opened);
    final card = find.textContaining('3 pending imports for this work');
    expect(card, findsOneWidget);
    expect(
      t.getTopLeft(card).dy,
      lessThan(t.getTopLeft(find.text('Simplify, simplify.')).dy),
    );
    await t.tap(find.text('Review'));
    expect(opened, ['opened']);
  });

  testWidgets('with nothing waiting the page says nothing about imports', (
    t,
  ) async {
    await open(t, 0, []);
    expect(find.textContaining('pending import'), findsNothing);
  });
}
