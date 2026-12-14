import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';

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
}
