import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'edge_fade_row.dart';
import 'large_text.dart';

/// One choice of a few, drawn as one segmented button whatever the room. A segment narrower than its word breaks it
/// mid-word ("Sho / w"), so where a label would not fit its segment whole the button gives way a step at a time: the
/// icons and the tick go, where there are any; the segments take less padding; a label of two words or more takes two
/// lines, broken between its words; and past that the button keeps its words whole and scrolls sideways under a fade.
///
/// Every segmented button in the app is this one (`segments_rule_test.dart`), so no control breaks a word at large
/// text. It may stand in a dialog, which asks its contents how wide they would like to be.
class FittingSegments<T> extends StatefulWidget {
  const FittingSegments({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.icon,
    this.tick = false,
    this.buttonStyle,
    this.buttonKey,
    this.labelKey,
  });

  final List<T> values;
  final String Function(T) label;
  final T selected;

  /// Null draws the button as one that cannot be pressed.
  final ValueChanged<T>? onChanged;

  /// A glyph before each label, left out where the labels would not fit beside them.
  final IconData Function(T)? icon;

  /// Whether the chosen segment also wears a tick, left out like the glyphs where it would not fit.
  final bool tick;
  final ButtonStyle? buttonStyle;

  /// Keys of the button itself and of each label.
  final Key? buttonKey;
  final Key Function(T)? labelKey;

  @override
  State<FittingSegments<T>> createState() => _FittingSegmentsState<T>();
}

class _FittingSegmentsState<T> extends State<FittingSegments<T>> {
  /// A segment's padding either side of its label, as Material has it and at its closest.
  static const double _roomy = 12, _close = 4;

  /// A segment's border.
  static const double _border = 2;

  /// The corners of a button whose labels take two lines.
  static const double _corner = 16;

  /// The air over and under a label at large text. Material draws the outline 8 shorter than the segment, worked out
  /// from the type before it was enlarged, so without it one line stands on the outline and two stand out of it.
  static const double _air = 8;

  /// The icon's size at normal text, and the gap after it at normal text and at twice that, as Material has them.
  static const double _icon = 18, _iconGap = 8, _iconGapLarge = 4;

  /// A segment with a glyph is padded as Material's own button with an icon is, whatever the button's style says
  /// (flutter/flutter#173944): this much across at normal text, and at twice that.
  static const double _iconPad = 28, _iconPadLarge = 8;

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
    final style =
        widget.buttonStyle?.textStyle?.resolve(const {}) ??
        Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final roomy =
        widget.buttonStyle?.padding
            ?.resolve(const {})
            ?.resolve(direction)
            .left ??
        _roomy;
    // the widest label on one line, and the widest run that no line may be broken inside
    var widest = 0.0;
    var word = 0.0;
    var chosen = 0.0;
    for (final v in widget.values) {
      final painter = TextPainter(
        text: TextSpan(text: widget.label(v), style: style),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      widest = math.max(widest, painter.maxIntrinsicWidth);
      word = math.max(word, painter.minIntrinsicWidth);
      if (v == widget.selected) chosen = painter.maxIntrinsicWidth;
      painter.dispose();
    }
    final marked = widget.icon != null || widget.tick;
    final growth = (scaler.scale(14) / 14 - 1).clamp(0.0, 1.0);
    final glyph = marked
        ? scaler.scale(_icon) + lerpDouble(_iconGap, _iconGapLarge, growth)!
        : 0.0;
    final glyphPad = marked
        ? lerpDouble(_iconPad, _iconPadLarge, growth)!
        : 2 * roomy;

    Widget button(
      ButtonStyle? style, {
      bool icons = false,
      bool wrap = false,
    }) => SegmentedButton<T>(
      key: widget.buttonKey,
      style: style,
      segments: [
        for (final v in widget.values)
          ButtonSegment(
            value: v,
            icon: icons && widget.icon != null ? Icon(widget.icon!(v)) : null,
            label: Text(
              widget.label(v),
              key: widget.labelKey?.call(v),
              softWrap: wrap,
              textAlign: TextAlign.center,
            ),
          ),
      ],
      selected: {widget.selected},
      showSelectedIcon: icons && widget.tick,
      onSelectionChanged: widget.onChanged == null
          ? null
          : (s) => widget.onChanged!(s.single),
    );

    final large = isLargeText(context);
    // the button's style with the segments' padding [side] either side, or as it came where that is null
    ButtonStyle? padded(double? side) {
      if (side == null && !large) return widget.buttonStyle;
      return (widget.buttonStyle ?? const ButtonStyle()).copyWith(
        visualDensity: large ? VisualDensity.standard : null,
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: side ?? roomy,
            vertical: large ? _air : 0,
          ),
        ),
      );
    }

    final n = widget.values.length;
    final line = scaler.scale(style?.fontSize ?? 14) * (style?.height ?? 1.43);
    return _Intrinsics(
      narrow: n * (word + 2 * _close + _border),
      wide: n * (widest + glyph + glyphPad + _border),
      height: math.max(48, line + 16),
      child: LayoutBuilder(
        builder: (context, box) {
          // what a segment has left for padding round a thing [width] wide
          double room(double width) => box.maxWidth / n - width - _border;
          // every segment wears its glyph, but only the chosen one the tick; Material gives each its whole share, so
          // none of it is set aside for a border here
          final wearing = widget.icon != null ? widest : chosen;
          if (marked &&
              box.maxWidth / n - wearing - glyph >= glyphPad &&
              room(widest) >= 2 * _close) {
            return button(padded(null), icons: true);
          }
          final spare = room(widest);
          if (spare >= 2 * roomy) return button(padded(null));
          if (spare >= 2 * _close) return button(padded(_close));
          if (room(word) >= 2 * _close) {
            // two lines make a tall pill, whose round ends would cut the start of a line: its corners are squarer
            return button(
              padded(_close)!.copyWith(
                shape: const WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(_corner)),
                  ),
                ),
              ),
              wrap: true,
            );
          }
          _showChosen();
          return EdgeFade(
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: button(padded(null), icons: marked),
            ),
          );
        },
      ),
    );
  }
}

/// Answers for a [LayoutBuilder], which cannot say how big it would like to be: a dialog asks before it lays out.
class _Intrinsics extends SingleChildRenderObjectWidget {
  const _Intrinsics({
    required this.narrow,
    required this.wide,
    required this.height,
    super.child,
  });

  final double narrow, wide, height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIntrinsics(narrow, wide, height);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderIntrinsics renderObject,
  ) {
    if (renderObject.narrow == narrow &&
        renderObject.wide == wide &&
        renderObject.height == height) {
      return;
    }
    renderObject
      ..narrow = narrow
      ..wide = wide
      ..height = height
      ..markNeedsLayout();
  }
}

class _RenderIntrinsics extends RenderProxyBox {
  _RenderIntrinsics(this.narrow, this.wide, this.height);

  double narrow, wide, height;

  @override
  double computeMinIntrinsicWidth(double height) => narrow;

  @override
  double computeMaxIntrinsicWidth(double height) => wide;

  @override
  double computeMinIntrinsicHeight(double width) => height;

  @override
  double computeMaxIntrinsicHeight(double width) => height;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(wide, height));
}
