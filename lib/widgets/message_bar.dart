import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/elevation.dart';

/// THE APP'S MESSAGE BAR. Every message goes through the one [AppMessenger], so what is true of all of them is said
/// here and at none of the places that raise one:
///
/// - a message with a button goes by itself too, after [actionMessageLife] at least; only a screen reader's user
///   keeps it until they press or dismiss it;
/// - a page ends above the message while it stands ([AboveTheMessage], and `FloatingPlayer` for the tabs), so the
///   message lies over no row and no button (ADR-0141).

/// How long a message with a button stays at the least: the longest Material gives a message bar, so there is time to
/// read it and to press Undo. A message that asked for longer (an update, 12 seconds) keeps its own.
const actionMessageLife = Duration(seconds: 10);

/// Between the message and the screen's foot, and between the page's end and the message.
const double _under = 16, _over = 8;

/// Says [words] in the message bar, over whatever stood there, so the same press says it again rather than queueing
/// behind the last answer (ADR-0168). Every message that takes the place of the last is raised here.
void sayMessage(
  ScaffoldMessengerState messenger,
  String words, {
  SnackBarAction? action,
}) => messenger
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(words), action: action));

/// The app's [ScaffoldMessenger].
class AppMessenger extends ScaffoldMessenger {
  const AppMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _AppMessengerState();
}

class _AppMessengerState extends ScaffoldMessengerState {
  /// The height a page leaves at its foot for the message standing there now; 0 with none.
  final _room = ValueNotifier<double>(0);

  /// The height of each drawing of a message: one for each page that draws it.
  final _drawn = <Object, double>{};

  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) => super.showSnackBar(
    _ours(snackBar),
    snackBarAnimationStyle: snackBarAnimationStyle,
  );

  SnackBar _ours(SnackBar bar) {
    final pressable = bar.action != null;
    return SnackBar(
      key: bar.key,
      content: _Drawn(messenger: this, child: bar.content),
      backgroundColor: bar.backgroundColor,
      elevation: bar.elevation,
      margin: bar.margin,
      padding: bar.padding,
      width: bar.width,
      shape: bar.shape,
      hitTestBehavior: bar.hitTestBehavior,
      behavior: bar.behavior,
      action: bar.action,
      actionOverflowThreshold: bar.actionOverflowThreshold,
      showCloseIcon: bar.showCloseIcon,
      closeIconColor: bar.closeIconColor,
      duration: pressable && bar.duration < actionMessageLife
          ? actionMessageLife
          : bar.duration,
      // Flutter keeps a message with a button until it is dismissed, and since it stopped asking about screen readers
      // itself, saying otherwise would take an Undo from someone who needs longer to reach it
      persist: pressable
          ? MediaQuery.accessibleNavigationOf(context)
          : bar.persist,
      animation: bar.animation,
      onVisible: bar.onVisible,
      dismissDirection: bar.dismissDirection,
      clipBehavior: bar.clipBehavior,
    );
  }

  void _stands(Object drawing, double? height) {
    if (!mounted) return;
    if (height == null) {
      _drawn.remove(drawing);
    } else {
      _drawn[drawing] = height;
    }
    _room.value = _drawn.isEmpty
        ? 0
        : _drawn.values.reduce(math.max) + _under + _over;
  }

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      MessageRoom(notifier: _room, child: super.build(context));
}

/// A message's words, telling the messenger how tall the bar round them came out.
class _Drawn extends StatefulWidget {
  const _Drawn({required this.messenger, required this.child});

  final _AppMessengerState messenger;
  final Widget child;

  @override
  State<_Drawn> createState() => _DrawnState();
}

class _DrawnState extends State<_Drawn> {
  void _measure(Duration _) {
    if (!mounted) return;
    RenderObject? bar;
    context.visitAncestorElements((e) {
      if (e.widget is! Material) return true;
      bar = e.findRenderObject();
      return false;
    });
    final box = bar;
    if (box is RenderBox && box.hasSize) {
      widget.messenger._stands(this, box.size.height);
    }
  }

  @override
  void dispose() {
    final messenger = widget.messenger;
    // the tree is locked while it is taken apart, so the pages are told at the end of the frame
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => messenger._stands(this, null))
      ..ensureVisualUpdate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // measured again when what sizes the bar changes
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    SchedulerBinding.instance.addPostFrameCallback(_measure);
    return widget.child;
  }
}

/// How much of a page's foot the message takes.
class MessageRoom extends InheritedNotifier<ValueNotifier<double>> {
  const MessageRoom({super.key, super.notifier, required super.child});

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<MessageRoom>()
          ?.notifier
          ?.value ??
      0;

  /// Whether a message stands over the app, asked of the messenger itself, so a page that has already left the
  /// message's room can ask too. It does not listen.
  static bool standing(BuildContext context) =>
      (context.findAncestorStateOfType<_AppMessengerState>()?._room.value ??
          0) >
      0;

  /// [child], a part of a page that already ends above the message: nothing in it leaves the message's room again.
  static Widget taken({required Widget child}) => MessageRoom(child: child);
}

/// A page's body, ending above the message while one stands: its lists scroll to their last row clear of it, its foot
/// buttons stand over it, and a list that was at its end stays at its end.
class AboveTheMessage extends StatefulWidget {
  const AboveTheMessage({super.key, required this.child});

  final Widget child;

  @override
  State<AboveTheMessage> createState() => _AboveTheMessageState();
}

class _AboveTheMessageState extends State<AboveTheMessage> {
  /// A page is never squeezed shorter than this: with the keyboard up there is little left to give.
  static const double _least = 200;

  @override
  Widget build(BuildContext context) {
    final room = MessageRoom.of(context);
    final media = MediaQuery.of(context);
    // what already lies under the message: the phone's gesture bar, or the page's floating button, which the message
    // stands over
    final button = Scaffold.maybeOf(context)?.hasFloatingActionButton ?? false;
    final under = button
        ? math.max(kFloatingActionButtonMargin, media.padding.bottom) + 56
        : media.padding.bottom;
    return LayoutBuilder(
      builder: (context, box) {
        final end = room == 0
            ? 0.0
            : math.min(under + room, math.max(0.0, box.maxHeight - _least));
        // at once, as the padding the page gives up goes: by steps, a list at its end drops first and then climbs
        return Padding(
          padding: EdgeInsets.only(bottom: end),
          child: HoldTheEnd(
            child: FadeOverTheMessage(
              fade: end > 0,
              child: MediaQuery(
                data: end == 0
                    ? media
                    : media.removePadding(removeBottom: true),
                child: MessageRoom.taken(child: widget.child),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Keeps a list that is at its end at its end when the page under it is made shorter for a message, so its last row
/// comes up clear. A list anywhere else does not move.
class HoldTheEnd extends StatefulWidget {
  const HoldTheEnd({super.key, required this.child});

  final Widget child;

  @override
  State<HoldTheEnd> createState() => _HoldTheEndState();
}

class _HoldTheEndState extends State<HoldTheEnd> {
  ScrollBehavior? _outer;
  late ScrollBehavior _behavior;

  /// Whether a message stands over the page.
  bool _standing() => mounted && MessageRoom.standing(context);

  @override
  Widget build(BuildContext context) {
    final outer = ScrollConfiguration.of(context);
    // one behaviour for as long as the app's own stays: a new one each build would make every list anew
    if (!identical(outer, _outer)) {
      _outer = outer;
      _behavior = outer.copyWith(
        physics: _EndHeld(_standing, parent: outer.getScrollPhysics(context)),
      );
    }
    return ScrollConfiguration(behavior: _behavior, child: widget.child);
  }
}

class _EndHeld extends ScrollPhysics {
  const _EndHeld(this.standing, {super.parent});

  final ValueGetter<bool> standing;

  @override
  _EndHeld applyTo(ScrollPhysics? ancestor) =>
      _EndHeld(standing, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling &&
        newPosition.axis == Axis.vertical &&
        oldPosition.extentAfter < 1 &&
        // the page got shorter, or gave up the padding it kept for the tabs, which it now ends above
        (newPosition.viewportDimension != oldPosition.viewportDimension ||
            newPosition.maxScrollExtent < oldPosition.maxScrollExtent) &&
        standing()) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

/// [child] fading out at its foot, where the page ends over a message: a row passing the page's end fades out there, as
/// it does under the tabs, rather than being cut by a line (ADR-0130). It is always in the tree and draws no layer
/// while [fade] is off: a page moved in or out of a mask is taken for a new one by its lists, which then lose their
/// hold on the end.
class FadeOverTheMessage extends SingleChildRenderObjectWidget {
  const FadeOverTheMessage({super.key, required this.fade, super.child});

  final bool fade;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFootFade(fade);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderFootFade).fade = fade;
}

class _RenderFootFade extends RenderShaderMask {
  _RenderFootFade(this._fade)
    : super(shaderCallback: _shade, blendMode: BlendMode.dstIn);

  static Shader _shade(Rect bounds) {
    final h = bounds.height;
    final from = h <= 0 ? 0.0 : (1 - Elevation.edgeEase / h).clamp(0.0, 1.0);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Colors.black, Colors.black, Colors.transparent],
      stops: [0, from, 1],
    ).createShader(bounds);
  }

  bool _fade;

  set fade(bool value) {
    if (value == _fade) return;
    _fade = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _fade && child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_fade) return super.paint(context, offset);
    layer = null;
    if (child != null) context.paintChild(child!, offset);
  }
}
