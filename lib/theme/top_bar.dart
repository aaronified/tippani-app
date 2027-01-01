import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/message_bar.dart';
import 'elevation.dart';
import 'material_surface.dart';

/// The top of a page (ADR-0119, after Lexodle's; ADR-0121): the bar has no background of its own. The page runs under
/// it, and everything the top holds floats as ONE surface ([TopBarUnit]) in the tab bar's own dress (the "shell"
/// material, a hairline of light, the [Lift.floating] shadow). The page fades out under that surface's foot as it fades
/// out under the tabs ([FadeUnderTheBar]), and a shadow falls from the very top of the screen. The tabs at the foot
/// float the same way, so the top and the foot of every page are one pair.
///
/// Two ways in, one look:
/// - a screen with a [ShellAppBar] sets `extendBodyBehindAppBar: true` on its [Scaffold] and builds its body in an
///   [UnderTheBar]; the bar casts [TopEdgeShadow] itself;
/// - a tab with a top of its own (Home, the boards) puts it over its page with [UnderTopBar].
///
/// Either way a list leaves [PageHead] at its top, so its first row starts clear of the bar and scrolls under it.
abstract final class PageHead {
  /// The air between the foot of the bar and the first row at rest.
  static const double air = 12;

  /// How far down the page the bar reaches: the status bar, the bar and anything the bar carries under its title. A
  /// page shown with no bar over it (on its own, in a test) leaves the status bar.
  static double bar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PageHeadScope>()?.top ??
      MediaQuery.paddingOf(context).top;

  /// Whether [context] is already under a bar that casts the shadow at the top of the screen.
  static bool shaded(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PageHeadScope>() != null;

  /// The room a list leaves above its first row: [bar] and [air].
  static double of(BuildContext context) => bar(context) + air;

  /// [child], a part of a page that already starts under the bar: nothing in it leaves the bar's room again.
  static Widget taken({required Widget child}) =>
      _PageHeadScope(top: 0, child: child);

  /// [padding] with its top moved down by [bar]: a list's own top, or [air] where it kept less.
  static EdgeInsets under(
    BuildContext context, [
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  ]) {
    final e = padding.resolve(Directionality.of(context));
    return e.copyWith(top: bar(context) + (e.top < air ? air : e.top));
  }
}

class _PageHeadScope extends InheritedWidget {
  const _PageHeadScope({required this.top, required super.child});

  final double top;

  @override
  bool updateShouldNotify(_PageHeadScope old) => old.top != top;
}

/// The body of a [Scaffold] whose [ShellAppBar] floats over it (`extendBodyBehindAppBar: true`): the scaffold hands
/// the body the bar's height as its top padding, and this keeps it for [PageHead] and takes it out of the padding the
/// page's own widgets see, which they were written to find at nothing.
///
/// [builder] gets a context under the bar, so the page's list can ask [PageHead] for its top. With [padded] the whole
/// body starts under the bar instead, for a page that does not scroll (or scrolls only inside a part of itself).
class UnderTheBar extends StatelessWidget {
  const UnderTheBar({super.key, required this.builder}) : padded = false;

  /// A body that starts under the bar and does not run under it.
  UnderTheBar.padded({super.key, required Widget child})
    : padded = true,
      builder = ((_) => child);

  final WidgetBuilder builder;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final status = MediaQuery.viewPaddingOf(context).top;
    // under a top that already fades the page (a board under the boards' header), a second fade would take the same
    // rows away twice
    final fades = !PageHead.shaded(context);
    final inner = _PageHeadScope(
      top: top,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: AboveTheMessage(child: Builder(builder: builder)),
      ),
    );
    if (padded) {
      return Padding(
        padding: EdgeInsets.only(top: top),
        child: inner,
      );
    }
    return UnderTheStatusBar(
      status: status,
      child: fades ? FadeUnderTheBar(foot: top, child: inner) : inner,
    );
  }
}

/// A page with a [Scaffold] of its own, shown under a bar that is not its own (a board under the boards' header): the
/// scaffold is told where that bar ends as the top padding it hands down, as it would be told of a bar of its own, so a
/// selection bar it opens sits under the header and its [UnderTheBar] starts the list there.
class UnderAnotherBar extends StatelessWidget {
  const UnderAnotherBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(top: PageHead.bar(context)),
      ),
      child: child,
    );
  }
}

/// [child] filling the page with [bar] floating over its top, the shadow of [TopEdgeShadow] between them: for a tab
/// whose top is its own (Home's status bar, the boards' pager), or for a page's own row of controls that stays put
/// while its list scrolls (the shelf's search). The bar is laid out first and the page is told how tall it came out,
/// so a list under it can start under it ([PageHead]) at any text size, with no frame drawn in between.
///
/// The bar is placed under the status bar, or under the bar this one sits under; the page runs up to the top. Only the
/// outermost casts the shadow, from the top of the screen, and fades the page out under its foot: a second one would
/// darken the same rows twice.
class UnderTopBar extends StatelessWidget {
  const UnderTopBar({super.key, required this.bar, required this.child});

  final Widget bar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final nested = PageHead.shaded(context);
    final above = PageHead.bar(context);
    return CustomMultiChildLayout(
      delegate: _UnderTopBarLayout(above),
      children: [
        LayoutId(
          id: _Part.page,
          // the bar's foot reaches the page as the least height it is offered (see _UnderTopBarLayout)
          child: UnderTheStatusBar(
            status: nested ? 0 : above,
            child: LayoutBuilder(
              builder: (context, box) {
                final page = _PageHeadScope(
                  top: box.minHeight,
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: SizedBox(height: box.maxHeight, child: child),
                  ),
                );
                return nested
                    ? page
                    : FadeUnderTheBar(foot: box.minHeight, child: page);
              },
            ),
          ),
        ),
        if (!nested) LayoutId(id: _Part.shadow, child: const TopEdgeShadow()),
        LayoutId(
          id: _Part.bar,
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: bar,
          ),
        ),
      ],
    );
  }
}

/// [child] fading out where it runs up under the top of the page, as a page fades out under the floating tabs at its
/// foot (ADR-0121): whole [Elevation.edgeEase] below [foot], half there, and gone [Elevation.edgeEase] above it. The
/// same measure at both ends, so the top falls off as hard as the foot does: a line of text is not read through the
/// margins beside the bar, or between it and the clock.
///
/// Always a mask, an opaque one where nothing is over the page ([foot] 0), so the page's tree keeps its shape (and a
/// search box in it its cursor) when the bar comes and goes.
class FadeUnderTheBar extends StatelessWidget {
  const FadeUnderTheBar({super.key, required this.foot, required this.child});

  /// Where the bar over the page ends, from the top of [child].
  final double foot;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    key: const ValueKey('fade-under-the-bar'),
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) {
      if (foot <= 0) {
        return const LinearGradient(colors: [Colors.black, Colors.black])
            .createShader(bounds);
      }
      final h = math.max(bounds.height, 1.0);
      double at(double y) => (y / h).clamp(0.0, 1.0);
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Colors.transparent,
          Colors.transparent,
          Colors.black,
          Colors.black,
        ],
        stops: [
          0,
          at(foot - Elevation.edgeEase),
          at(foot + Elevation.edgeEase),
          1,
        ],
      ).createShader(bounds);
    },
    child: child,
  );
}

/// Everything the top of a page holds, on ONE floating surface (ADR-0121): a bar's back button, title and actions and
/// the tabs under them; the boards' name, the search and a board's filters. One [FloatingControl] in the tab bar's own
/// dress, as wide as the page less [margin], its [children] stacked in it.
///
/// One widget for every top, so two tops that look the same are the same: the parts are rows inside it and never
/// float on surfaces of their own.
class TopBarUnit extends StatelessWidget {
  const TopBarUnit({super.key, required this.children});

  final List<Widget> children;

  /// The room round the surface: the page shows a little at its sides, as it does round the tabs.
  static const EdgeInsets margin = EdgeInsets.fromLTRB(8, 4, 8, 4);

  /// The surface's corners: a bar of one row reads as a pill, a taller one as a card with round ends.
  static const double radius = 28;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: FloatingControl(
      key: const ValueKey('top-bar-unit'),
      radius: radius,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// [child] cut off at the foot of the status bar, as Lexodle's pages are by their SafeArea: a page runs under the
/// floating controls of its bar, but never under the clock and the battery, which have no pill to stand on and would
/// be read against whatever line of text had scrolled up behind them. The strip stays the page's own background, with
/// the top-edge shadow over it.
class UnderTheStatusBar extends StatelessWidget {
  const UnderTheStatusBar({
    super.key,
    required this.status,
    required this.child,
  });

  final double status;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      status <= 0 ? child : ClipRect(clipper: _BelowTop(status), child: child);
}

class _BelowTop extends CustomClipper<Rect> {
  _BelowTop(this.top);

  final double top;

  // generous at the sides and the foot, so a shadow a row casts outward is not cut; only the top edge is a cut
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, top, size.width * 2, size.height * 2);

  @override
  bool shouldReclip(_BelowTop old) => old.top != top;
}

enum _Part { page, shadow, bar }

class _UnderTopBarLayout extends MultiChildLayoutDelegate {
  _UnderTopBarLayout(this.status);

  /// Where the bar goes: under the status bar, or under the bar above this one.
  final double status;

  @override
  void performLayout(Size size) {
    // the bar has the page's width, so a control in it can be placed on either side or in the middle
    final barSize = layoutChild(
      _Part.bar,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: size.height,
      ),
    );
    positionChild(_Part.bar, Offset(0, status));
    final foot = (status + barSize.height).clamp(0.0, size.height);
    // The page is as tall as the screen; the least height it is offered is where the bar ends, which is how its
    // LayoutBuilder learns it in this same layout pass.
    layoutChild(
      _Part.page,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: foot,
        maxHeight: size.height,
      ),
    );
    positionChild(_Part.page, Offset.zero);
    if (!hasChild(_Part.shadow)) return;
    layoutChild(
      _Part.shadow,
      BoxConstraints.tightFor(
        width: size.width,
        height: math
            .max(foot + Elevation.topEdgeReach, status + Elevation.topEdgeLeast)
            .clamp(0.0, size.height),
      ),
    );
    positionChild(_Part.shadow, Offset.zero);
  }

  @override
  bool shouldRelayout(_UnderTopBarLayout old) => old.status != status;
}

/// The shadow that falls from the top edge of the screen ([Elevation.topEdge]) and darkens what scrolls under the bar.
/// It fills the box it is given; the bar gives it its own height and [Elevation.topEdgeReach] more.
class TopEdgeShadow extends StatelessWidget {
  const TopEdgeShadow({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      key: const ValueKey('top-edge-shadow'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Elevation.topEdge(Theme.of(context).brightness),
          stops: Elevation.topEdgeStops,
        ),
      ),
      child: const SizedBox.expand(),
    ),
  );
}

/// A control of the top bar floating over the page: [child] on a pill of the "shell" material, the tab bar's colour,
/// with the tab bar's hairline and its [Lift.floating] shadow. A round button makes a circle, anything wider a pill.
///
/// A control that draws nothing (an action that is only there now and then) makes no pill: under the size of a
/// fingertip's mark, nothing is painted.
class FloatingControl extends StatelessWidget {
  const FloatingControl({super.key, required this.child, this.radius});

  final Widget child;

  /// The corners of a block of text that may run to more lines than a pill rounds well; a pill by default.
  final double? radius;

  /// The least size a pill is drawn at: smaller, its child is taken to be empty.
  static const double least = 20;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final round = BorderRadius.all(Radius.circular(radius ?? 999));
    return CustomPaint(
      painter: _PillShadow(
        Elevation.boxShadowsOf(context, Lift.floating),
        radius,
      ),
      foregroundPainter: _PillEdge(
        scheme.outlineVariant.withValues(alpha: .6),
        radius,
      ),
      child: ClipRRect(
        borderRadius: round,
        child: MaterialSurface(
          slot: 'shell',
          color: scheme.surfaceContainer,
          borderRadius: round,
          // ink for the buttons on the pill; the type of whatever holds the pill (a bar's title) is kept
          child: Material(
            type: MaterialType.transparency,
            textStyle: DefaultTextStyle.of(context).style,
            child: child,
          ),
        ),
      ),
    );
  }
}

RRect _pill(Size size, double? radius) => RRect.fromRectAndRadius(
  Offset.zero & size,
  Radius.circular(radius ?? size.shortestSide / 2),
);

class _PillShadow extends CustomPainter {
  _PillShadow(this.shadows, this.radius);

  final List<BoxShadow> shadows;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < FloatingControl.least) return;
    for (final s in shadows) {
      canvas.drawRRect(
        _pill(size, radius).shift(s.offset).inflate(s.spreadRadius),
        s.toPaint(),
      );
    }
  }

  @override
  bool shouldRepaint(_PillShadow old) =>
      old.radius != radius || !_same(old.shadows, shadows);
}

class _PillEdge extends CustomPainter {
  _PillEdge(this.color, this.radius);

  final Color color;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < FloatingControl.least) return;
    canvas.drawRRect(
      _pill(size, radius).deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_PillEdge old) =>
      old.color != color || old.radius != radius;
}

bool _same(List<BoxShadow> a, List<BoxShadow> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
