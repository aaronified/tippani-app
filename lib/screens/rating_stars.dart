import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/icon_sizes.dart';

/// The rating of a work as five stars, in half stars, as Letterboxd does it. Press the stars and drag left or
/// right to set it; let go to keep it. A tap sets the star under the finger; dragging past the left end clears it.
/// There is no number: the stars say it.
class RatingStars extends StatefulWidget {
  const RatingStars({
    super.key,
    required this.halves,
    required this.onChanged,
    this.size = IconSizes.standard,
    this.inherited = false,
    this.semanticLabel,
  });

  /// True when [halves] is not the reader's own rating but one a source holds (Grimmory, Audiobookshelf): the stars are
  /// drawn hollow and grey, and setting one makes the reader's own (ADR-0075).
  final bool inherited;

  /// What a screen reader says in place of "Rated n of 5 stars" (for a rating that says whose it is).
  final String? semanticLabel;

  /// 0 (none) to 10 (five stars).
  final int halves;

  /// Called once, when the finger lifts, with the new rating (0 to 10). Not called when it did not change.
  final ValueChanged<int> onChanged;
  final double size;

  @override
  State<RatingStars> createState() => _RatingStarsState();
}

class _RatingStarsState extends State<RatingStars> {
  /// The rating under the finger while it is down.
  int? _live;

  /// A star's box: the glyph grows with the reader's text (ADR-0127), so its box grows by the same measure, or five
  /// of them would be drawn over one another.
  double get _star => MediaQuery.textScalerOf(context).scale(widget.size);

  int _at(double dx) {
    final width = _star * 5;
    final f = (dx / width).clamp(0.0, 1.0);
    // half a star is a tenth of the width; the left edge (inside the first half) is "none"
    return math.max(0, (f * 10).round());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = _live ?? widget.halves;
    return Semantics(
      label:
          widget.semanticLabel ??
          context.tr('app.work.rating_label', {'stars': shown / 2}),
      child: GestureDetector(
        key: const ValueKey('rating-stars'),
        behavior: HitTestBehavior.opaque,
        onPanDown: (d) => setState(() => _live = _at(d.localPosition.dx)),
        onPanUpdate: (d) => setState(() => _live = _at(d.localPosition.dx)),
        onPanEnd: (_) => _finish(),
        onPanCancel: () => setState(() => _live = null),
        // a tap lifts without a drag: it sets the star it landed on
        onTapUp: (d) {
          _live = _at(d.localPosition.dx);
          _finish();
        },
        child: SizedBox(
          width: _star * 5,
          height: _star + 12,
          child: Row(
            children: [
              for (var i = 0; i < 5; i++)
                SizedBox.square(
                  dimension: _star,
                  child: Icon(
                    shown >= (i + 1) * 2
                        ? (widget.inherited && _live == null
                              ? Ti.star
                              : Ti.starFilled)
                        : shown == i * 2 + 1
                        ? (widget.inherited && _live == null
                              ? Ti.starHalf
                              : Ti.starHalfFilled)
                        : Ti.star,
                    size: widget.size,
                    color: shown >= i * 2 + 1
                        ? (widget.inherited && _live == null
                              ? scheme.onSurfaceVariant
                              : scheme.tertiary)
                        : scheme.outlineVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _finish() {
    final v = _live;
    setState(() => _live = null);
    if (v != null && v != widget.halves) widget.onChanged(v);
  }
}
