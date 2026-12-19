import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';

/// How far apart two colours look, as the gaps in red, green and blue added up (0 to 765).
int _apart(Color a, Color b) =>
    (((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) * 255).round();

void main() {
  for (final brightness in Brightness.values) {
    test('in the ${brightness.name} theme a delete is red and not the accent '
        'it sits beside', () {
      final theme = buildTheme(
        ColorScheme.fromSeed(seedColor: tippaniSeed, brightness: brightness),
      );
      final scheme = theme.colorScheme;
      final red = HSLColor.fromColor(scheme.error);
      // a red: its hue near 0, and full enough to be read as a warning and not a pastel
      expect(red.hue < 20 || red.hue > 340, isTrue, reason: '${red.hue}');
      expect(red.lightness, lessThan(0.7));
      // and far enough from the accent that a red trash beside a Save does not look like the same colour
      expect(_apart(scheme.error, scheme.primary), greaterThan(100));
    });
  }

  test('a count of things waiting wears the accent, not the danger red', () {
    final theme = buildTheme(ColorScheme.fromSeed(seedColor: tippaniSeed));
    expect(theme.badgeTheme.backgroundColor, theme.colorScheme.primary);
  });
}
