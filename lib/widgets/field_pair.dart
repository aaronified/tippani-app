import 'dart:math' as math;

import 'package:flutter/material.dart';

/// How wide a text field has to be for [label] to show whole while the field is empty, at the reader's text size: an
/// empty field draws its label at full size inside it, in the input's own style.
double fieldWidthFor(BuildContext context, String label) {
  final theme = Theme.of(context);
  final direction = Directionality.of(context);
  final painter = TextPainter(
    text: TextSpan(text: label, style: theme.textTheme.bodyLarge),
    textDirection: direction,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final padding =
      theme.inputDecorationTheme.contentPadding
          ?.resolve(direction)
          .horizontal ??
      24;
  // an outlined field also keeps a gap either side of its label (4 each), which counts against the label's room
  final width = painter.width + padding + 8;
  painter.dispose();
  return width;
}

/// Two text fields side by side where both labels fit whole, and one above the other where they would not: a label cut
/// to "Page or pos…" or "Port (op…" leaves the reader guessing what the field is for, and a phone at large text has
/// no room for two. [endWidth], when given, is the end field's least width, the start field taking the rest; without
/// it the two share the row.
class FieldPair extends StatelessWidget {
  const FieldPair({
    super.key,
    required this.start,
    required this.startLabel,
    required this.end,
    required this.endLabel,
    this.endWidth,
    this.startWidth,
    this.gap = 12,
  });

  final Widget start;
  final String startLabel;
  final Widget end;
  final String endLabel;
  final double? endWidth;

  /// The start field's least width, where what is typed in it needs more room than its label does.
  final double? startWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final startNeeds = fieldWidthFor(context, startLabel);
    final endNeeds = fieldWidthFor(context, endLabel);
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - gap;
        final least = endWidth;
        final endAt = least == null ? room / 2 : math.max(least, endNeeds);
        final fits =
            endAt >= endNeeds &&
            room - endAt >= math.max(startNeeds, startWidth ?? 0) &&
            (least == null || endAt <= room / 2);
        if (!fits) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [start, end],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            Expanded(child: start),
            if (least == null)
              Expanded(child: end)
            else
              SizedBox(width: endAt, child: end),
          ],
        );
      },
    );
  }
}
