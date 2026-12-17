import 'package:flutter/material.dart';

/// How far a surface stands off what is behind it. Every raised surface in the app is one of three, and its shadow comes
/// from here and nowhere else (ADR-0118): a per-screen shadow typed by hand is how a card on one screen came to float
/// while the same card on the next sat flat.
///
/// - [raised]: a surface with its own fill and edge that sits on the page or on a card — a card, a chip or pill, the
///   search field, a filled button, a tile, the slider's thumb.
/// - [floating]: something that stays put while the page moves under it — the tab bar, the mini-player, a floating
///   action button, a snack bar, a bar pinned to the bottom.
/// - [overlay]: something opened over the page — a dialog, a sheet, a menu, a popup, the tour's card.
///
/// A row inside a card, an outlined or text button, a divider and a bar that is the page's own top are flat: they are
/// part of the surface they sit on, not a layer over it.
enum Lift { raised, floating, overlay }

/// The shadows, per [Lift] and per theme. Two models draw them and both are tuned here: a surface Material draws (a
/// card, a chip, a dialog) takes [level] and [shadow] as its elevation and shadow colour; a surface the app draws itself
/// (the tab bar, the mini-player, a textured card) wears [boxShadows] through [Raised].
///
/// Dark is not light with the same numbers. A black shadow on a near-black page is all but invisible at the alpha that
/// reads as gentle on a white one, so dark goes deeper and darker: a light raised card casts black at 8–10%, a dark one
/// at 35–45%; Material's levels go from 1.5 to 3. That is visible without turning into a halo.
abstract final class Elevation {
  /// Material's elevation for [lift] in a theme of [brightness].
  static double level(Lift lift, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (lift) {
      Lift.raised => dark ? 3 : 1.5,
      Lift.floating => dark ? 8 : 6,
      Lift.overlay => dark ? 12 : 8,
    };
  }

  /// The colour Material casts a shadow in. Material already scales a shadow's darkness by its elevation, so this is
  /// plain black in both themes; the difference between them lives in [level].
  static Color shadow(Brightness brightness) => Colors.black;

  /// The box shadows a surface the app draws itself wears for [lift] in a theme of [brightness].
  static List<BoxShadow> boxShadows(Lift lift, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    Color k(double light, double darkAlpha) =>
        Colors.black.withValues(alpha: dark ? darkAlpha : light);
    return switch (lift) {
      Lift.raised => [
        BoxShadow(color: k(0.10, 0.45), blurRadius: 3, offset: Offset(0, 1)),
        BoxShadow(color: k(0.08, 0.35), blurRadius: 8, offset: Offset(0, 3)),
      ],
      Lift.floating => [
        BoxShadow(
          color: k(0.18, 0.55),
          blurRadius: 20,
          spreadRadius: 1,
          offset: Offset(0, 6),
        ),
      ],
      Lift.overlay => [
        BoxShadow(color: k(0.22, 0.60), blurRadius: 28, offset: Offset(0, 10)),
      ],
    };
  }

  /// [level] for the theme of [context].
  static double of(BuildContext context, [Lift lift = Lift.raised]) =>
      level(lift, Theme.of(context).brightness);

  /// [shadow] for the theme of [context].
  static Color shadowOf(BuildContext context) =>
      shadow(Theme.of(context).brightness);

  /// [boxShadows] for the theme of [context].
  static List<BoxShadow> boxShadowsOf(
    BuildContext context, [
    Lift lift = Lift.raised,
  ]) => boxShadows(lift, Theme.of(context).brightness);

  /// The room a row that scrolls sideways leaves above and below raised children, so their shadows are not cut off by
  /// its edge. A scroller clips to its own box; without this a chip's shadow ended in a hard line under it.
  static const EdgeInsets room = EdgeInsets.only(top: 1, bottom: 4);
}

/// Casts the shadow of [lift] under [child], in [shape] (a rounded rectangle of [borderRadius] when no shape is given).
/// The surface the app draws itself goes inside; this draws only the shadow, so a textured card keeps its texture.
class Raised extends StatelessWidget {
  const Raised({
    super.key,
    required this.child,
    this.lift = Lift.raised,
    this.shape,
    this.borderRadius = BorderRadius.zero,
  });

  final Widget child;
  final Lift lift;
  final ShapeBorder? shape;
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context) {
    final given = shape;
    // only the outline's shape: a border drawn here would sit under the surface, a second edge beside its own
    final outline = given is OutlinedBorder
        ? given.copyWith(side: BorderSide.none)
        : given ?? RoundedRectangleBorder(borderRadius: borderRadius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: outline,
        shadows: Elevation.boxShadowsOf(context, lift),
      ),
      child: child,
    );
  }
}
