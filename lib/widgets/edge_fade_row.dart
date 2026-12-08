import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A row that scrolls sideways when it is longer than the space it has. Where more is hidden past an edge, that edge
/// fades out (an edge mask), so a long name or a run of tags reads as "there is more this way" instead of being cut
/// off hard. Nothing fades when everything fits.
class EdgeFadeRow extends StatefulWidget {
  const EdgeFadeRow({
    super.key,
    required this.children,
    this.gap = 8,
    this.fade = 24,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  final List<Widget> children;

  /// Space between the children.
  final double gap;

  /// How wide the fade is.
  final double fade;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  State<EdgeFadeRow> createState() => _EdgeFadeRowState();
}

class _EdgeFadeRowState extends State<EdgeFadeRow> {
  final _controller = ScrollController();
  bool _before = false;
  bool _after = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _measure(ScrollMetrics m) {
    final before = m.extentBefore > 1;
    final after = m.extentAfter > 1;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final fade = widget.fade;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        // metrics change while laying out; settle after the frame
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _measure(n.metrics);
        });
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _measure(n.metrics),
        child: EdgeMask(
          axis: Axis.horizontal,
          before: _before,
          after: _after,
          fade: fade,
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: widget.crossAxisAlignment,
              children: [
                for (var i = 0; i < widget.children.length; i++) ...[
                  if (i > 0) SizedBox(width: widget.gap),
                  widget.children[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades the [before] and [after] edges of its child along [axis] over [fade] logical pixels, or over [share] of its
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
