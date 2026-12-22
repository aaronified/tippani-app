import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/elevation.dart';

/// A panel that floats beside [anchor] and over whatever is open, the way a menu does, instead of taking over the
/// screen. A tap outside it, or Escape, closes it. It opens below the anchor when there is room there and above it when
/// there is not, and it never leaves the screen.
///
/// This is the one place the detail popups' pickers (colour, tags, who said it, language, position) get their frame, so
/// all of them open, place and close alike.
Future<T?> showAnchoredPopup<T>(
  BuildContext anchor, {
  required WidgetBuilder builder,
  double width = 320,
}) {
  final box = anchor.findRenderObject() as RenderBox;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return showGeneralDialog<T>(
    context: anchor,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(anchor).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, a, _, child) =>
        FadeTransition(opacity: a, child: child),
    pageBuilder: (ctx, _, _) => _Anchored(
      rect: rect,
      width: width,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(ctx).pop(),
        },
        child: Focus(autofocus: true, child: builder(ctx)),
      ),
    ),
  );
}

class _Anchored extends StatelessWidget {
  const _Anchored({
    required this.rect,
    required this.width,
    required this.child,
  });

  final Rect rect;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final screen = mq.size;
    final w = width.clamp(0, screen.width - 16).toDouble();
    final left = rect.left.clamp(8.0, screen.width - w - 8).toDouble();
    final below = screen.height - mq.viewInsets.bottom - rect.bottom - 12;
    final above = rect.top - mq.padding.top - 12;
    final down = below >= 260 || below >= above;
    final maxH = (down ? below : above).clamp(120.0, 520.0).toDouble();
    return Stack(
      children: [
        Positioned(
          left: left,
          width: w,
          top: down ? rect.bottom + 4 : null,
          bottom: down ? null : screen.height - rect.top + 4,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: Material(
              elevation: Elevation.of(context, Lift.overlay),
              shadowColor: Elevation.shadowOf(context),
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}
