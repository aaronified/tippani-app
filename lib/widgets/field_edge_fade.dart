import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A text box that scrolls its own words says so as other scrollers do: the words fade into the box at the end that has
/// more, and a box that shows everything wears no fade. Only the words fade, so the outline and the label stay whole,
/// which is why this is not a mask over the box as `VerticalEdgeFade` is over a list.
class FieldEdgeFade extends StatefulWidget {
  const FieldEdgeFade({super.key, required this.child});

  /// A [TextField] of several lines.
  final Widget child;

  @override
  State<FieldEdgeFade> createState() => _FieldEdgeFadeState();
}

class _FieldEdgeFadeState extends State<FieldEdgeFade> {
  bool _above = false, _below = false;

  bool _measure(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return false;
    final above = m.extentBefore > 1;
    final below = m.extentAfter > 1;
    if (above != _above || below != _below) {
      // metrics change while laying out; settle after the frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _above = above;
            _below = below;
          });
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final box = theme.inputDecorationTheme;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => n.depth == 0 ? _measure(n.metrics) : false,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => n.depth == 0 ? _measure(n.metrics) : false,
        child: WordsFade(
          above: _above,
          below: _below,
          colour: box.filled
              ? box.fillColor ?? theme.colorScheme.surfaceContainerHighest
              : theme.colorScheme.surface,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Paints [colour], fading out, over the top or bottom of the words in the text box below it.
class WordsFade extends SingleChildRenderObjectWidget {
  const WordsFade({
    super.key,
    required this.above,
    required this.below,
    required this.colour,
    super.child,
  });

  final bool above, below;
  final Color colour;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWordsFade(above, below, colour);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderWordsFade)
      ..above = above
      ..below = below
      ..colour = colour
      ..markNeedsPaint();
  }
}

class _RenderWordsFade extends RenderProxyBox {
  _RenderWordsFade(this.above, this.below, this.colour);

  bool above, below;
  Color colour;

  /// How high each fade is: about a line, as a sideways one is about a thumb.
  static const double _fade = 24;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (!above && !below) return;
    RenderEditable? words;
    void find(RenderObject o) {
      if (o is RenderEditable) words = o;
      if (words == null) o.visitChildren(find);
    }

    visitChildren(find);
    final found = words;
    if (found == null) return;
    final area = MatrixUtils.transformRect(
      found.getTransformTo(this),
      Offset.zero & found.size,
    ).shift(offset);
    void band(Rect rect, Alignment from, Alignment to) =>
        context.canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: from,
              end: to,
              colors: [colour, colour.withValues(alpha: 0)],
            ).createShader(rect),
        );
    if (above) {
      band(
        Rect.fromLTWH(area.left, area.top, area.width, _fade),
        Alignment.topCenter,
        Alignment.bottomCenter,
      );
    }
    if (below) {
      band(
        Rect.fromLTWH(area.left, area.bottom - _fade, area.width, _fade),
        Alignment.bottomCenter,
        Alignment.topCenter,
      );
    }
  }
}
