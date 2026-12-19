import 'package:flutter/material.dart';

import '../theme/elevation.dart';

/// The page's floating button ("Add a book", "Add a film, show or game", "Approve all"): an extended
/// [FloatingActionButton] that casts the [Lift.floating] box shadow the floating tabs cast, and wears their hairline.
///
/// Material's own elevation drew it: a shadow cast by a light from above, black, a few pixels under the button. On a
/// light page it read as a faint smudge under the foot; on a dark one it could not be seen at all, so the one button
/// on the screen that floats sat as flat as a label beside the tabs, which float (ADR-0119). Every floating button in
/// the app is this one (`floating_button_rule_test.dart`), so a new screen's button cannot go back to Material's.
class FloatingButton extends StatelessWidget {
  const FloatingButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.heroTag,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  /// As [FloatingActionButton.heroTag]; the shared default where none is given.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shape =
        theme.floatingActionButtonTheme.shape ??
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        );
    return Raised(
      lift: Lift.floating,
      shape: shape,
      child: FloatingActionButton.extended(
        heroTag: heroTag ?? const _SharedTag(),
        onPressed: onPressed,
        icon: icon,
        label: label,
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

/// The hero tag a [FloatingButton] carries when it is given none, as [FloatingActionButton]'s own default does.
class _SharedTag {
  const _SharedTag();

  @override
  String toString() => '<shared floating button tag>';
}
