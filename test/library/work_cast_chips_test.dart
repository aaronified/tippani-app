import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

/// A work with many characters shows them as chips in rows that stand apart, not over one another (#363).
void main() {
  // short names, a performer under a name, and one that takes three lines
  final names = [
    'Maria-Ximena Esperanza Guadalupe de los Ángeles Fernández-Villaseñor y Castellanos-Oyarzábal',
    for (var i = 2; i <= 8; i++) 'Character number $i',
  ];

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('the rows of characters stand 8 apart at text $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Notes'));
      await lib.setWorkDetails(
        w.id,
        WorkDetails(cast: [for (final n in names) CastMember(character: n)]),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: WorkScreen(store: lib, workId: w.id, picker: NoPicker()),
        ),
      );
      await tester.pumpAndSettle();

      // each chip as it is seen: the surface the name is printed on
      final chips = [
        for (final n in names)
          tester.getRect(
            find
                .ancestor(of: find.text(n), matching: find.byType(Material))
                .first,
          ),
      ]..sort((a, b) => a.top.compareTo(b.top));
      var rows = 1;
      for (var i = 1; i < chips.length; i++) {
        for (var j = 0; j < i; j++) {
          expect(chips[i].overlaps(chips[j]), isFalse, reason: names.first);
        }
        if (chips[i].top >= chips[i - 1].center.dy) {
          rows++;
          expect(chips[i].top - chips[i - 1].bottom, closeTo(8, 0.6));
        }
      }
      expect(rows, greaterThan(2), reason: 'there are rows to compare');
    });
  }
}
