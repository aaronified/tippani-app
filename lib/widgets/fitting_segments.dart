import 'package:flutter/material.dart';

import 'chip_wrap.dart';

/// One choice of a few, drawn as a segmented button where every label fits its segment whole, and as a row of chips
/// that wraps where one would not: a segment narrower than its word breaks it mid-word ("Sho / w", "Gam / e"), which
/// at large text on a phone is every segment.
class FittingSegments<T> extends StatelessWidget {
  const FittingSegments({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.buttonStyle,
  });

  final List<T> values;
  final String Function(T) label;
  final T selected;
  final ValueChanged<T> onChanged;

  /// For the segmented form only.
  final ButtonStyle? buttonStyle;

  /// A segment's padding and border either side of its label.
  static const double _segmentChrome = 12 * 2 + 2;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = 0.0;
    for (final v in values) {
      final painter = TextPainter(
        text: TextSpan(text: label(v), style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth / values.length >= widest + _segmentChrome) {
          return SegmentedButton<T>(
            style: buttonStyle,
            segments: [
              for (final v in values)
                ButtonSegment(value: v, label: Text(label(v))),
            ],
            selected: {selected},
            showSelectedIcon: false,
            onSelectionChanged: (s) => onChanged(s.single),
          );
        }
        return ChipWrap(
          children: [
            for (final v in values)
              ChoiceChip(
                label: Text(label(v)),
                selected: v == selected,
                onSelected: (_) => onChanged(v),
              ),
          ],
        );
      },
    );
  }
}
