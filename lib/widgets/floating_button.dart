import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/elevation.dart';
import '../theme/icon_sizes.dart';

/// THE APP'S FLOATING BUTTON ("Add a quote", "Add a book"), standing on the box shadow and the hairline the tab bar
/// wears (ADR-0119). Material's own elevation draws a physical-model shadow that all but vanishes on a dark page, so the
/// button rose off the page only in light.
///
/// It is a small round button with its glyph alone (ADR-0128): a button with its words lay over the page's text and
/// the rows' own buttons, and took most of the foot of a page with the mini player up. The words are its tooltip and
/// what a screen reader says. [FloatingButton.worded] keeps the words on the button, for the presses where they say
/// what is about to be done (how many are approved or applied) and for a button that stands in the page itself.
class FloatingButton extends StatelessWidget {
  const FloatingButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required String this.tooltip,
    this.heroTag,
  }) : words = null;

  const FloatingButton.worded({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget this.words,
    this.heroTag,
  }) : tooltip = null;

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget? words;
  final String? tooltip;

  /// As [FloatingActionButton.heroTag]; the shared default where none is given.
  final Object? heroTag;

  /// How wide the round button is drawn: Material's small one, grown where the reader's large text has grown the glyph
  /// (ADR-0127) past the room in it.
  static double sideOf(BuildContext context) => math.max(
    40,
    MediaQuery.textScalerOf(context).scale(IconSizes.standard) + 8,
  );

  /// Where a page's Scaffold puts the round button: Material's place at the foot's end, but in the page's margin
  /// rather than 16 in from it, so it stays clear of a card's own button (Review on the waiting imports).
  static const FloatingActionButtonLocation location = _InTheMargin();

  @override
  Widget build(BuildContext context) =>
      words == null ? _round(context) : _worded(context);

  // A button that cannot be pressed looks it, and lies flat as a disabled filled button does: Material's floating
  // button has no disabled colours of its own, so one with no press drew exactly like a live one (#339). The fill is
  // opaque, since the page scrolls under it.
  Color? _offFill(ColorScheme s) => onPressed != null
      ? null
      : Color.alphaBlend(s.onSurface.withValues(alpha: 0.12), s.surface);

  Color? _offInk(ColorScheme s) =>
      onPressed != null ? null : s.onSurface.withValues(alpha: 0.38);

  Widget _round(BuildContext context) {
    final theme = Theme.of(context);
    final fab = theme.floatingActionButtonTheme;
    final side = sideOf(context);
    final shape = CircleBorder(
      side: switch (fab.shape) {
        final OutlinedBorder b => b.side,
        _ => BorderSide.none,
      },
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        // the shadow is drawn round the circle, not round the larger box a finger may press
        Positioned.fill(
          child: Center(
            child: SizedBox.square(
              dimension: side,
              child: Raised(
                lift: Lift.floating,
                shape: const CircleBorder(),
                flat: onPressed == null,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        Theme(
          data: theme.copyWith(
            floatingActionButtonTheme: fab.copyWith(
              smallSizeConstraints: BoxConstraints.tight(Size.square(side)),
            ),
          ),
          child: FloatingActionButton.small(
            heroTag: heroTag ?? const _SharedTag(),
            tooltip: tooltip,
            onPressed: onPressed,
            backgroundColor: _offFill(theme.colorScheme),
            foregroundColor: _offInk(theme.colorScheme),
            shape: shape,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            elevation: 0,
            focusElevation: 0,
            hoverElevation: 0,
            highlightElevation: 0,
            disabledElevation: 0,
            child: icon,
          ),
        ),
      ],
    );
  }

  Widget _worded(BuildContext context) {
    final theme = Theme.of(context);
    final shape =
        theme.floatingActionButtonTheme.shape ??
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        );
    return Raised(
      lift: Lift.floating,
      shape: shape,
      flat: onPressed == null,
      child: FloatingActionButton.extended(
        heroTag: heroTag ?? const _SharedTag(),
        onPressed: onPressed,
        backgroundColor: _offFill(theme.colorScheme),
        foregroundColor: _offInk(theme.colorScheme),
        icon: icon,
        label: words!,
        // the shadow is the box shadow above; Material's would be a second one under it
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
      ),
    );
  }
}

/// [FloatingActionButtonLocation.endFloat] with 4 beside the button's box instead of 16. The box is 48 where the
/// circle in it is smaller, so the circle itself is 4 to 8 from the screen's edge.
class _InTheMargin extends FloatingActionButtonLocation {
  const _InTheMargin();

  static const double _further = kFloatingActionButtonMargin - 4;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry scaffoldGeometry) {
    final at = FloatingActionButtonLocation.endFloat.getOffset(
      scaffoldGeometry,
    );
    final rtl = scaffoldGeometry.textDirection == TextDirection.rtl;
    return at.translate(rtl ? -_further : _further, 0);
  }

  @override
  String toString() => 'FloatingButton.location';
}

/// The hero tag a [FloatingButton] carries when it is given none, as [FloatingActionButton]'s own default does.
class _SharedTag {
  const _SharedTag();

  @override
  String toString() => '<shared floating button tag>';
}
