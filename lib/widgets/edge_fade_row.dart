import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// How wide a sideways fade is, in logical pixels: the server's `EDGE_FADE_X` (26px). Sideways it is spacing, so it does
/// not grow with the type: what it has to clear is a thumb, not a word.
const double edgeFadeX = 26;

/// A row that scrolls sideways when it is longer than the space it has. Where more is hidden past an edge, that edge
/// fades out (an edge mask), so a long name or a run of tags reads as "there is more this way" instead of being cut
/// off hard. Nothing fades when everything fits.
///
/// Every row of controls that scrolls sideways is one of these or sits in an [EdgeFade] (ADR-0118); a bare sideways
/// scroller fails `edge_fade_rule_test.dart`.
class EdgeFadeRow extends StatelessWidget {
  const EdgeFadeRow({
    super.key,
    required this.children,
    this.gap = 8,
    this.fade = edgeFadeX,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;

  /// Space between the children.
  final double gap;

  /// How wide the fade is.
  final double fade;
  final CrossAxisAlignment crossAxisAlignment;

  /// Space inside the scroller round the row: the page's margin, which scrolls away under the fade, and
  /// `Elevation.room` where the children are raised, so their shadows are not cut off by the scroller's edge.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => EdgeFade(
    fade: fade,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        crossAxisAlignment: crossAxisAlignment,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Fades the edges of the sideways scroller [child] that it can still scroll toward, measured from the scroller itself,
/// as the server's `useEdgeScroll` does: "start", "end", both, or no fade at all for a row that fits. The fade follows
/// the position, so it comes and goes as the row is scrolled. A right-to-left row, or one laid out `reverse`, scrolls
/// from the right, and its start is then the right-hand edge: the fade is put by which way the scroller runs, not by
/// left and right.
///
/// For a sideways list built lazily ([ListView]) or with a controller of its own; a plain row of controls is an
/// [EdgeFadeRow].
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.child, this.fade = edgeFadeX});

  /// A scroller along [Axis.horizontal].
  final Widget child;

  /// How wide the fade is.
  final double fade;

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  bool _left = false;
  bool _right = false;

  bool _measure(ScrollMetrics m) {
    if (m.axis != Axis.horizontal) return false;
    // a scroller parked at its end can still report a fraction of a pixel left: the server's EDGE_SLACK
    final before = m.extentBefore > 1;
    final after = m.extentAfter > 1;
    final fromRight = m.axisDirection == AxisDirection.left;
    final left = fromRight ? after : before;
    final right = fromRight ? before : after;
    if (left != _left || right != _right) {
      setState(() {
        _left = left;
        _right = right;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth != 0) return false;
        // metrics change while laying out; settle after the frame
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _measure(n.metrics);
        });
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => n.depth == 0 ? _measure(n.metrics) : false,
        child: EdgeMask(
          axis: Axis.horizontal,
          before: _left,
          after: _right,
          fade: widget.fade,
          child: widget.child,
        ),
      ),
    );
  }
}

/// The same for a scroller that runs up and down: the top fades while there is more above, the bottom while there is
/// more below, and a list that fits wears no fade. For a part of a screen that scrolls on its own above a part that
/// stays put, where a line cut by the edge would otherwise look like the end of the content.
class VerticalEdgeFade extends StatefulWidget {
  const VerticalEdgeFade({super.key, required this.child, this.share = 0.08});

  /// A scroller along [Axis.vertical].
  final Widget child;

  /// How much of the height each fade takes.
  final double share;

  @override
  State<VerticalEdgeFade> createState() => _VerticalEdgeFadeState();
}

class _VerticalEdgeFadeState extends State<VerticalEdgeFade> {
  bool _top = false, _bottom = false;

  bool _measure(ScrollMetrics m) {
    if (m.axis != Axis.vertical) return false;
    // a list that starts at its foot counts "before" from the bottom
    final fromFoot = m.axisDirection == AxisDirection.up;
    final top = (fromFoot ? m.extentAfter : m.extentBefore) > 1;
    final bottom = (fromFoot ? m.extentBefore : m.extentAfter) > 1;
    if (top != _top || bottom != _bottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _top = top;
            _bottom = bottom;
          });
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 ? _measure(n.metrics) : false,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) => n.depth == 0 ? _measure(n.metrics) : false,
          child: EdgeMask(
            axis: Axis.vertical,
            before: _top,
            after: _bottom,
            share: widget.share,
            child: widget.child,
          ),
        ),
      );
}

/// Fades the [before] (left or top) and [after] (right or bottom) edges of its child along [axis] over [fade] logical pixels, or over [share] of its
/// length when that is given. A mask is a layer of its own, the size of the child, so where neither edge fades it
/// draws the child as it is and makes no layer at all: a card's row of tags that fits, or a sheet that does not
/// scroll, costs nothing.
class EdgeMask extends SingleChildRenderObjectWidget {
  const EdgeMask({
    super.key,
    required this.axis,
    required this.before,
    required this.after,
    this.fade = 24,
    this.share,
    super.child,
  });

  final Axis axis;
  final bool before, after;
  final double fade;
  final double? share;

  @override
  RenderEdgeMask createRenderObject(BuildContext context) => RenderEdgeMask(
    axis: axis,
    before: before,
    after: after,
    fade: fade,
    share: share,
  );

  @override
  void updateRenderObject(BuildContext context, RenderEdgeMask renderObject) =>
      renderObject
        ..axis = axis
        ..before = before
        ..after = after
        ..fade = fade
        ..share = share;
}

class RenderEdgeMask extends RenderProxyBox {
  RenderEdgeMask({
    required this._axis,
    required this._before,
    required this._after,
    required this._fade,
    this._share,
  });

  Axis _axis;
  set axis(Axis v) {
    if (v == _axis) return;
    _axis = v;
    markNeedsPaint();
  }

  bool _before, _after;
  set before(bool v) {
    if (v == _before) return;
    _before = v;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  set after(bool v) {
    if (v == _after) return;
    _after = v;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  double _fade;
  set fade(double v) {
    if (v == _fade) return;
    _fade = v;
    markNeedsPaint();
  }

  double? _share;
  set share(double? v) {
    if (v == _share) return;
    _share = v;
    markNeedsPaint();
  }

  bool get _masks => child != null && (_before || _after);

  @override
  bool get alwaysNeedsCompositing => _masks;

  @override
  ShaderMaskLayer? get layer => super.layer as ShaderMaskLayer?;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_masks) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    final rect = Offset.zero & size;
    final length = _axis == Axis.horizontal ? rect.width : rect.height;
    final f = _share ?? (length <= 0 ? 0.0 : (_fade / length).clamp(0.0, 0.5));
    final shader = LinearGradient(
      begin: _axis == Axis.horizontal
          ? Alignment.centerLeft
          : Alignment.topCenter,
      end: _axis == Axis.horizontal
          ? Alignment.centerRight
          : Alignment.bottomCenter,
      colors: [
        _before ? Colors.transparent : Colors.black,
        Colors.black,
        Colors.black,
        _after ? Colors.transparent : Colors.black,
      ],
      stops: [0, f, 1 - f, 1],
    ).createShader(rect);
    layer ??= ShaderMaskLayer();
    layer!
      ..shader = shader
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(layer!, super.paint, offset);
  }
}
