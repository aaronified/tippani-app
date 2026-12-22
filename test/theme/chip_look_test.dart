import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';

/// A CHOICE ON A SHEET LOOKS LIKE A BUTTON (the Shelf sheet's Reading, Paused, Abandoned, Finished printed as plain words).
/// It knows what a chip is drawn as, an outline round it: the same one the app's outlined buttons wear. The pixels are
/// read through the shape the chip is painted with, since no widget test can compare two colours that are nearly alike.
void main() {
  for (final b in Brightness.values) {
    testWidgets('an unchosen choice chip has an outline in $b', (t) async {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFFB4482D),
        brightness: b,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(scheme),
          home: Material(
            color: scheme.surfaceContainerLow,
            child: Center(
              child: ChoiceChip(
                label: const Text('Paused'),
                selected: false,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      final shape = t
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(ChoiceChip),
                  matching: find.byType(Material),
                )
                .first,
          )
          .shape;
      expect(shape, isA<OutlinedBorder>());
      final side = (shape! as OutlinedBorder).side;
      expect(side.style, BorderStyle.solid);
      expect(side.width, greaterThan(0));
      expect(side.color, scheme.outlineVariant);
    });
  }

  // A CHIP'S GLYPH SITS BY ITS WORD (review F-057: 16 dp between them, where the chip's edge was 13 from the glyph and
  // a word sits 8 from the next). Knows the chip and its glyph by type, as the test above does: the gap is between two drawings.
  for (final scale in [1.0, 1.5]) {
    testWidgets('a chip\'s glyph sits close by its word, at ${scale}x text', (
      t,
    ) async {
      final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFFB4482D));
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(scheme),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            // as the app draws at the reader's text scale: the glyph grows with the words and its slot with it
            // (ADR-0127)
            child: Builder(
              builder: (c) => Theme(
                data: forTextScale(Theme.of(c), MediaQuery.textScalerOf(c)),
                child: Material(
                  child: Center(
                    child: ActionChip(
                      avatar: const Icon(Ti.externalLink, size: 16),
                      label: const Text('Wikipedia'),
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final chip = t.getRect(find.byType(ActionChip));
      final glyph = t.getRect(find.byType(Icon));
      final word = t.getRect(find.text('Wikipedia'));
      final gap = word.left - glyph.right;
      expect(gap, lessThanOrEqualTo(12));
      expect(
        glyph.left - chip.left,
        greaterThanOrEqualTo(8),
        reason: 'not crowding the edge either',
      );
    });
  }
}
