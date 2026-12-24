import 'package:flutter/material.dart';

import 'edge_fade_row.dart';

/// One choice of a few, drawn as one segmented button whatever the room. Where a label would not fit its segment whole
/// (a segment narrower than its word breaks it mid-word, "Sho / w"), the segments take less padding; where that is not
/// enough either, the button keeps its words whole and scrolls sideways under a fade.
class FittingSegments<T> extends StatefulWidget {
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
  final ButtonStyle? buttonStyle;

  @override
  State<FittingSegments<T>> createState() => _FittingSegmentsState<T>();
}

class _FittingSegmentsState<T> extends State<FittingSegments<T>> {
  /// A segment's padding either side of its label, as Material has it and at its closest.
  static const double _roomy = 12, _close = 4;

  /// A segment's border.
  static const double _border = 2;

  final _scroll = ScrollController();
  var _shown = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the chosen segment into sight, once, when the button is first too long for its row. Moves only the
  /// button's own scroller, never the page it stands on.
  void _showChosen() {
    if (_shown) return;
    _shown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      final segment =
          (p.maxScrollExtent + p.viewportDimension) / widget.values.length;
      final at = widget.values.indexOf(widget.selected);
      _scroll.jumpTo(
        (segment * (at + 0.5) - p.viewportDimension / 2).clamp(
          0,
          p.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = 0.0;
    for (final v in widget.values) {
      final painter = TextPainter(
        text: TextSpan(text: widget.label(v), style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    Widget button(ButtonStyle? style) => SegmentedButton<T>(
      style: style,
      segments: [
        for (final v in widget.values)
          ButtonSegment(
            value: v,
            label: Text(widget.label(v), softWrap: false),
          ),
      ],
      selected: {widget.selected},
      showSelectedIcon: false,
      onSelectionChanged: (s) => widget.onChanged(s.single),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth / widget.values.length - widest - _border;
        if (room >= 2 * _roomy) return button(widget.buttonStyle);
        final close = (widget.buttonStyle ?? const ButtonStyle()).copyWith(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: _close),
          ),
        );
        if (room >= 2 * _close) return button(close);
        _showChosen();
        return EdgeFade(
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: button(widget.buttonStyle),
          ),
        );
      },
    );
  }
}
