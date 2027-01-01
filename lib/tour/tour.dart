import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../l10n/l10n.dart';
import 'tour_store.dart';
import '../theme/elevation.dart';

/// One stop of the tour: a sentence about one real control.
class TourStep {
  const TourStep({
    required this.id,
    required this.title,
    required this.body,
    this.target,
    this.before,
    this.needs,
    this.within,
  });

  final String id;
  final String title;
  final String body;

  /// The control this step points at. Null for a step about the app as a whole, which is drawn in the middle. A step
  /// whose target is not on this phone's screen is skipped, never shown pointing at nothing.
  final GlobalKey? target;

  /// What puts the control in view (open the tab it is on). Runs when the step is about to be shown.
  final VoidCallback? before;

  /// What must be there for the step to be shown at all, where [target] is drawn only once [before] has opened its
  /// page: the tab's own button stands for the page. Null asks [target] itself.
  final GlobalKey? needs;

  /// The surface the ring stays inside (the floating tabs, for one of its buttons); the screen where null.
  final GlobalKey? within;
}

/// A tour that is running; [done] completes when it ends, however it ends.
class TourRun {
  TourRun._(this._entry, this.done, this._finish);

  final OverlayEntry _entry;
  final Future<void> done;
  final void Function() _finish;

  /// Ends the tour without remembering anything (the screen under it went away).
  void cancel() {
    if (_entry.mounted) _entry.remove();
    _finish();
  }
}

/// Starts a tour over [context]'s overlay. How it ended is written to [store].
///
/// A hand-built overlay and no package (ADR-0027): a dimmed screen with a hole over the control, and a card that
/// rests on one line low on the screen, so its buttons stay under the same thumb from stop to stop. The line is just
/// above the highest of [restAbove] that is on screen (the add button, the tabs), which the card must not cover.
TourRun startTour(
  BuildContext context, {
  required List<TourStep> steps,
  List<GlobalKey> restAbove = const [],
  TourStore? store,
}) {
  final done = Completer<void>();
  late final OverlayEntry entry;
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  entry = OverlayEntry(
    builder: (_) => _TourOverlay(
      steps: steps,
      restAbove: restAbove,
      onEnd: (outcome) {
        if (entry.mounted) entry.remove();
        if (outcome != null) store?.remember(outcome);
        finish();
      },
    ),
  );
  Overlay.of(context).insert(entry);
  return TourRun._(entry, done.future, finish);
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({
    required this.steps,
    required this.restAbove,
    required this.onEnd,
  });

  final List<TourStep> steps;
  final List<GlobalKey> restAbove;
  final void Function(TourOutcome?) onEnd;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay>
    with WidgetsBindingObserver {
  int _at = -1;
  Rect? _hole;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _show(0, 1);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The system Back is a Skip: it must not put the app away with the tour still drawn over it. The overlay is not a
  // route, so a PopScope cannot hear it; the binding offers the press to every observer, and this one answers.
  @override
  Future<bool> didPopRoute() async {
    widget.onEnd(TourOutcome.dismissed);
    return true;
  }

  // The phone turned, or the text size changed: the control is somewhere else, so it is measured again.
  @override
  void didChangeMetrics() => _remeasure();

  @override
  void didChangeTextScaleFactor() => _remeasure();

  void _remeasure() {
    if (!_shown) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_shown || _at < 0) return;
      _whenInView(widget.steps[_at], () {
        final s = widget.steps[_at];
        final rect = _measure(s);
        if (s.target != null && rect == null) {
          // the control is gone (a tab hidden under the tour): move on rather than point at nothing
          _show(_at + 1, 1);
          return;
        }
        // set even when unchanged: the card's line may have moved where the ring has not
        setState(() => _hole = rect);
      });
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  /// The control is built at all (a hidden section or a missing feature leaves it unbuilt).
  bool _built(GlobalKey? key) {
    if (key == null) return true;
    final o = key.currentContext?.findRenderObject();
    return o is RenderBox && o.attached && o.hasSize && !o.size.isEmpty;
  }

  /// Scrolls a control on a long page to where it can be seen, clear of the bar and of the card. True when the page
  /// moved, which another frame has to draw before the control can be measured.
  bool _reveal(TourStep s) {
    final c = s.target?.currentContext;
    final position = c == null ? null : Scrollable.maybeOf(c)?.position;
    final at = _rectOf(s.target);
    if (position == null || at == null) return false;
    // already clear of the bar and in the upper part of the screen: left where the reader knows it
    final bar = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final half = MediaQuery.sizeOf(context).height * 0.6;
    if (at.top >= bar && at.bottom <= half) return false;
    final was = position.pixels;
    Scrollable.ensureVisible(c!, alignment: 0.2);
    return position.pixels != was;
  }

  /// [then] once [s]'s control is in view.
  void _whenInView(TourStep s, VoidCallback then) {
    if (!_reveal(s)) return then();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) then();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  Rect? _rectOf(GlobalKey? key) {
    if (key == null || !_built(key)) return null;
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    final overlay = context.findRenderObject() as RenderBox;
    return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  }

  /// The control can be seen right now: built, and not on a tab that is not the open one.
  Rect? _measure(TourStep s) {
    final c = s.target?.currentContext;
    if (c == null || !_built(s.target)) return null;
    var hidden = false;
    c.visitAncestorElements((e) {
      final w = e.widget;
      if (w is Offstage && w.offstage) hidden = true;
      return !hidden;
    });
    if (hidden) return null;
    return _rectOf(s.target);
  }

  /// The ring: a little outside the control, by the same amount all round, and never over the edge of the surface the
  /// control is on (or of the screen), where it is drawn a little inside the control instead.
  Rect _ring(TourStep s, Rect control, Size screen) {
    final bounds = _rectOf(s.within) ?? Offset.zero & screen;
    final room = [
      control.left - bounds.left,
      control.top - bounds.top,
      bounds.right - control.right,
      bounds.bottom - control.bottom,
    ].reduce(math.min);
    return control.inflate((room - 4).clamp(-4.0, 6.0));
  }

  List<int> get _available => [
    for (var i = 0; i < widget.steps.length; i++)
      if (_built(widget.steps[i].needs ?? widget.steps[i].target)) i,
  ];

  void _show(int i, int dir) {
    if (i < 0 || i >= widget.steps.length) {
      if (i >= widget.steps.length) widget.onEnd(TourOutcome.finished);
      return;
    }
    final s = widget.steps[i];
    if (!_built(s.needs ?? s.target)) {
      _show(i + dir, dir);
      return;
    }
    s.before?.call();
    // the frame that draws what `before` changed comes first, then the control can be measured
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _whenInView(s, () {
        final rect = _measure(s);
        if (s.target != null && rect == null) {
          _show(i + dir, dir);
          return;
        }
        setState(() {
          _at = i;
          _hole = rect;
          _shown = true;
        });
      });
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final step = widget.steps[_at];
    final avail = _available;
    final n = avail.indexOf(_at) + 1;
    final total = avail.length;
    final last = avail.isEmpty || avail.last == _at;
    final first = avail.isEmpty || avail.first == _at;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return BlockSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final control = _hole;
          final hole = control == null ? null : _ring(step, control, size);
          final pad = MediaQuery.paddingOf(context);
          final top = pad.top + 12;
          final bottom = size.height - pad.bottom - 12;
          var rest = bottom;
          for (final k in widget.restAbove) {
            final r = _rectOf(k);
            if (r != null) rest = math.min(rest, r.top - 12);
          }
          // on a very short screen the line stays low enough to leave the card room above it
          final line = math.max(
            rest,
            math.min(bottom, top + size.height * 0.6),
          );
          final end =
              hole ??
              Rect.fromCenter(
                center: size.center(Offset.zero),
                width: 0,
                height: 0,
              );
          return Stack(
            children: [
              // the scrim takes every press, so a stray tap does not reach the screen under the tour
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: ExcludeSemantics(
                    child: TweenAnimationBuilder<Rect?>(
                      tween: RectTween(end: end),
                      duration: animate
                          ? const Duration(milliseconds: 260)
                          : Duration.zero,
                      curve: Curves.easeOutCubic,
                      builder: (context, r, _) => CustomPaint(
                        painter: _ScrimPainter(
                          hole: hole == null ? null : r,
                          scrim: scheme.scrim.withValues(alpha: 0.78),
                          ring: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (hole != null)
                // draws nothing: it marks where the ring is, for whoever has to check it is on the right control
                Positioned.fromRect(
                  rect: hole,
                  child: const IgnorePointer(
                    child: SizedBox.expand(key: ValueKey('tour-spotlight')),
                  ),
                ),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _CardPlace(
                    hole: hole,
                    top: top,
                    line: line,
                    bottom: bottom,
                  ),
                  child: _Card(
                    step: step,
                    n: n,
                    total: total,
                    first: first,
                    last: last,
                    onSkip: () => widget.onEnd(TourOutcome.dismissed),
                    onBack: () => _show(_at - 1, -1),
                    onNext: () => last
                        ? widget.onEnd(TourOutcome.finished)
                        : _show(_at + 1, 1),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Where the card goes: its foot on [line], the same at every stop, so Next does not move about. Only where the card
/// would then cover the ring does it go to the other side of it.
class _CardPlace extends SingleChildLayoutDelegate {
  const _CardPlace({
    required this.hole,
    required this.top,
    required this.line,
    required this.bottom,
  });

  final Rect? hole;
  final double top, line, bottom;

  bool _low(Size size) => hole != null && hole!.center.dy > size.height / 2;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final h = hole;
    final room = h == null
        ? line - top
        : _low(size)
        ? math.min(line, h.top - 12) - top
        : bottom - (h.bottom + 12);
    return BoxConstraints(
      maxWidth: math.min(420, math.max(0, size.width - 32)),
      // never so little that the buttons have nowhere to be
      maxHeight: math.max(room, size.height / 3),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final h = hole;
    var y = line - childSize.height;
    if (h != null) {
      y = _low(size)
          ? math.min(line, h.top - 12) - childSize.height
          : math.min(math.max(y, h.bottom + 12), bottom - childSize.height);
    }
    return Offset((size.width - childSize.width) / 2, math.max(y, top));
  }

  @override
  bool shouldRelayout(_CardPlace old) =>
      old.hole != hole ||
      old.top != top ||
      old.line != line ||
      old.bottom != bottom;
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({required this.hole, required this.scrim, required this.ring});

  final Rect? hole;
  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRect(Offset.zero & size);
    RRect? r;
    if (hole != null) {
      r = RRect.fromRectAndRadius(hole!, const Radius.circular(18));
      path.addRRect(r);
    }
    canvas.drawPath(
      path..fillType = PathFillType.evenOdd,
      Paint()..color = scrim,
    );
    if (r != null) {
      canvas.drawRRect(
        r,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter old) =>
      old.hole != hole || old.scrim != scrim || old.ring != ring;
}

class _Card extends StatelessWidget {
  const _Card({
    required this.step,
    required this.n,
    required this.total,
    required this.first,
    required this.last,
    required this.onSkip,
    required this.onBack,
    required this.onNext,
  });

  final TourStep step;
  final int n;
  final int total;
  final bool first;
  final bool last;
  final VoidCallback onSkip;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = context.tr('app.tour.count', {'n': n, 'total': total});
    return Material(
      key: const ValueKey('tour-card'),
      color: scheme.surfaceContainerHigh,
      elevation: Elevation.of(context, Lift.overlay),
      shadowColor: Elevation.shadowOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                // what a screen reader says when the step changes: the sentence, then where we are
                child: Semantics(
                  key: const ValueKey('tour-text'),
                  container: true,
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Text(
                              step.title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            count,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(step.body, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Skip at the start, Back and Next at the end, as in every dialog; where large text leaves no room the two
            // wrap, Next still at the end
            Row(
              children: [
                // on the last stop Done ends it, so a Skip beside it would be a second way to say the same thing
                if (!last)
                  TextButton(
                    // its word starts where the card's words do
                    style: TextButton.styleFrom(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      minimumSize: const Size(48, 48),
                      alignment: AlignmentDirectional.centerStart,
                    ),
                    onPressed: onSkip,
                    child: Text(context.tr('app.tour.skip')),
                  ),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (!first)
                        TextButton(
                          onPressed: onBack,
                          child: Text(context.tr('app.tour.back')),
                        ),
                      FilledButton(
                        onPressed: onNext,
                        child: Text(
                          last
                              ? context.tr('app.tour.done')
                              : context.tr('app.tour.next'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
