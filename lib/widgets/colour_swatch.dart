import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// A colour to choose, as a round swatch. The chosen one wears a ring round it and a tick on it; its colour is never
/// changed, so yellow stays yellow. One widget for every place a colour is picked from dots, so they look alike.
class ColourSwatch extends StatelessWidget {
  const ColourSwatch({
    super.key,
    required this.colour,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  /// A glyph on the dot, for a choice that is a source of colours rather than one colour.
  final IconData? icon;

  final Color colour;

  /// What the colour is called, for a screen reader and a long press.
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // the tick grows with the reader's text as every icon does, and the dot with it, so the tick stays inside it
    final tick = MediaQuery.textScalerOf(context).scale(IconSizes.dense);
    final dot = tick + 12;
    final dark =
        ThemeData.estimateBrightnessForColor(colour) == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          // a finger's room round the ring, which stands clear of the dot with the page showing between them
          child: Container(
            width: math.max(48, dot + 10),
            height: math.max(48, dot + 10),
            alignment: Alignment.center,
            child: Container(
              width: dot + 10,
              height: dot + 10,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  width: 2.5,
                  color: selected ? scheme.onSurface : Colors.transparent,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colour,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.outline),
                ),
                child: icon != null || selected
                    ? Icon(
                        icon ?? Ti.check,
                        size: IconSizes.dense,
                        color: dark ? Colors.white : Colors.black,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
