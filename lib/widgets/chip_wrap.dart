import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A pill the app draws itself, in a [ChipWrap]: it is as high as what is seen, with none of the air a Material chip
/// keeps round its pill, so the wrap gives it that air and its rows stand as far apart as the others'.
class BarePill extends StatelessWidget {
  const BarePill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Chips that wrap, with the rows as far apart as the chips in a row are ([gap]).
///
/// A Material chip keeps a box for the finger round its pill (48dp round 32dp, or 40 round 28 where it is compact),
/// and a plain [Wrap] puts two rows' boxes end to end, so the pills stood 16 to 25 apart down and 8 across. Here the
/// boxes of two rows overlap by the air round the pills; neither pill is covered.
class ChipWrap extends StatelessWidget {
  const ChipWrap({
    super.key,
    required this.children,
    this.compact = false,
    this.tall = false,
    this.crossAxisAlignment = WrapCrossAlignment.start,
  });

  final List<Widget> children;

  /// Whether the chips are [VisualDensity.compact] ones: their pills and their boxes are smaller.
  final bool compact;

  /// Draws the pills 40 high, as the buttons of a shelf's toolbar are.
  final bool tall;

  final WrapCrossAlignment crossAxisAlignment;

  /// Between two pills, across and down.
  static const double gap = 8;

  /// Material's chip: the least height of its pill inside the outline, the box round it, and what [tall] adds above
  /// and under the label.
  static const double _pill = 32, _box = 48, _tall = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = theme.chipTheme.labelStyle ?? theme.textTheme.labelLarge;
    final line =
        MediaQuery.textScalerOf(context).scale(label?.fontSize ?? 14) *
        (label?.height ?? 20 / 14);
    // how much a chip's density takes off its box (the pill loses half as much)
    final density = compact
        ? VisualDensity.compact.baseSizeAdjustment.dy
        : theme.visualDensity.baseSizeAdjustment.dy;
    final outline = theme.chipTheme.side?.width ?? 1;
    final pill =
        math.max(_pill, line) +
        (tall ? 2 * _tall : 0) +
        2 * outline +
        density / 2;
    final box = theme.materialTapTargetSize == MaterialTapTargetSize.padded
        ? math.max(_box + density, pill)
        : pill;
    final air = box - pill;
    final wrap = Wrap(
      spacing: gap,
      runSpacing: gap - air,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (final child in children)
          _Aired(box: box, air: air, bare: child is BarePill, child: child),
      ],
    );
    if (!tall) return wrap;
    return ChipTheme(
      data: theme.chipTheme.copyWith(
        labelPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: _tall,
        ),
      ),
      child: wrap,
    );
  }
}

/// Gives a chip with no air of its own the air a chip of one line keeps round its pill: a chip taller than [box] (a
/// label of two lines) and a [BarePill] of any height. Without it they would overlap the rows above and under them.
class _Aired extends SingleChildRenderObjectWidget {
  const _Aired({
    required this.box,
    required this.air,
    required this.bare,
    super.child,
  });

  final double box, air;
  final bool bare;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAired(box, air, bare);

  @override
  void updateRenderObject(BuildContext context, _RenderAired renderObject) {
    renderObject
      ..box = box
      ..air = air
      ..bare = bare
      ..markNeedsLayout();
  }
}

class _RenderAired extends RenderShiftedBox {
  _RenderAired(this.box, this.air, this.bare) : super(null);

  double box, air;
  bool bare;

  /// What is added above and under a child that is [height] high.
  double _pad(double height) => bare || height > box + 0.5 ? air / 2 : 0;

  Size _around(Size child) => constraints.constrain(
    Size(child.width, child.height + 2 * _pad(child.height)),
  );

  // a dialog measures what it holds before laying it out
  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final size = child!.getDryLayout(constraints);
    return constraints.constrain(
      Size(size.width, size.height + 2 * _pad(size.height)),
    );
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final height = child!.getMinIntrinsicHeight(width);
    return height + 2 * _pad(height);
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final height = child!.getMaxIntrinsicHeight(width);
    return height + 2 * _pad(height);
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    (child!.parentData! as BoxParentData).offset = Offset(
      0,
      _pad(child!.size.height),
    );
    size = _around(child!.size);
  }
}
