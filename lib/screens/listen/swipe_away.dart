import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';

/// A card a sideways swipe carries off, in either direction, after which [onGone] runs (ADR-0130). A short or slow drag
/// springs back. While [held], the card only gives a little under the finger and shakes back into place: a swipe does
/// not stop a book that is being listened to. A screen reader is offered [label] in place of the swipe, unless held.
class SwipeAway extends StatefulWidget {
  const SwipeAway({
    super.key,
    required this.held,
    required this.label,
    required this.onGone,
    required this.child,
  });

  final bool held;
  final String label;
  final Future<void> Function() onGone;
  final Widget child;

  @override
  State<SwipeAway> createState() => _SwipeAwayState();
}

class _SwipeAwayState extends State<SwipeAway>
    with SingleTickerProviderStateMixin {
  /// A held card moves a quarter as far as the finger, to [_most] at most, and shakes from [_least] at least.
  static const double _give = 0.25, _most = 28, _least = 10;

  /// Far enough to carry the card off, as a share of its width, or fast enough, in logical pixels a second.
  static const double _far = 0.4, _fast = 700;

  static const _shake = SpringDescription(mass: 1, stiffness: 700, damping: 14);

  /// How far the card stands from its place.
  late final _x = AnimationController.unbounded(vsync: this);
  double _finger = 0;

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    _finger += d.primaryDelta ?? 0;
    _x.value = widget.held
        ? _finger.sign * math.min(_most, _finger.abs() * _give)
        : _finger;
  }

  Future<void> _release(DragEndDetails d) async {
    final speed = d.primaryVelocity ?? 0;
    if (widget.held) {
      final side = _finger == 0 ? speed.sign : _finger.sign;
      await _x.animateWith(
        SpringSimulation(_shake, side * math.max(_x.value.abs(), _least), 0, 0),
      );
      // the spring stops within a hair of its place, not on it
      if (mounted && !_x.isAnimating) _x.value = 0;
      return;
    }
    final width = context.size!.width;
    final flung = speed.abs() > _fast && speed.sign == _finger.sign;
    if (!flung && _finger.abs() < width * _far) return _settle();
    await _x.animateTo(
      _finger.sign * MediaQuery.sizeOf(context).width,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeIn,
    );
    if (!mounted) return;
    // it began to play on its way off
    if (widget.held) return _settle();
    await widget.onGone();
  }

  Future<void> _settle() => _x.animateTo(
    0,
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final held = widget.held;
    return Semantics(
      onDismiss: held ? null : widget.onGone,
      customSemanticsActions: held
          ? null
          : {CustomSemanticsAction(label: widget.label): widget.onGone},
      child: GestureDetector(
        // the drag would otherwise be offered to a screen reader as a way to scroll
        excludeFromSemantics: true,
        onHorizontalDragStart: (_) {
          _x.stop();
          _finger = 0;
        },
        onHorizontalDragUpdate: _drag,
        onHorizontalDragEnd: _release,
        onHorizontalDragCancel: _settle,
        child: AnimatedBuilder(
          animation: _x,
          builder: (context, child) =>
              Transform.translate(offset: Offset(_x.value, 0), child: child),
          child: widget.child,
        ),
      ),
    );
  }
}
