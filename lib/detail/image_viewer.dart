import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../widgets/message_bar.dart';

/// One thing the viewer offers beside the picture (change it, frame it). It closes the viewer and then runs, so the
/// page underneath is the one that redraws.
class ViewerAction {
  const ViewerAction(this.label, this.run, {this.icon});

  final String label;
  final IconData? icon;
  final Future<void> Function() run;
}

/// Opens a picture full screen over a checkerboard in the theme's own surfaces, so a transparent logo or cut-out reads
/// as what it is instead of vanishing into whatever colour sits behind it. Pinch to zoom, a cross to leave.
Future<void> showImageViewer(
  BuildContext context, {
  required Widget image,
  required String title,
  List<ViewerAction> actions = const [],
}) async {
  ViewerAction? chosen;
  await Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      fullscreenDialog: true,
      pageBuilder: (ctx, _, _) => _Viewer(
        image: image,
        title: title,
        actions: actions,
        onAction: (a) {
          chosen = a;
          Navigator.of(ctx).pop();
        },
      ),
    ),
  );
  if (chosen != null) await chosen!.run();
}

class _Viewer extends StatelessWidget {
  const _Viewer({
    required this.image,
    required this.title,
    required this.actions,
    required this.onAction,
  });

  final Widget image;
  final String title;
  final List<ViewerAction> actions;
  final ValueChanged<ViewerAction> onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _Checks(
              scheme.surfaceContainer,
              scheme.surfaceContainerHigh,
            ),
          ),
          // the picture and its buttons end above a message that is standing; the ground stays to the foot
          AboveTheMessage(
            child: Stack(
              fit: StackFit.expand,
              children: [
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 64, 16, 96),
                    child: InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: image),
                    ),
                  ),
                ),
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('common.action.close.label'),
                            icon: const Icon(Ti.x),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (actions.isNotEmpty)
                  SafeArea(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final a in actions)
                              FilledButton.tonalIcon(
                                onPressed: () => onAction(a),
                                icon: a.icon == null
                                    ? null
                                    : Icon(a.icon, size: 18),
                                label: Text(a.label),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws the chequered ground a picture sits on, so a transparent one shows where it is clear.
void paintChecks(Canvas canvas, Size size, Color a, Color b) {
  const s = 16.0;
  canvas.drawRect(Offset.zero & size, Paint()..color = a);
  final p = Paint()..color = b;
  for (var y = 0; y * s < size.height; y++) {
    for (var x = 0; x * s < size.width; x++) {
      if ((x + y).isOdd) {
        canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), p);
      }
    }
  }
}

class _Checks extends CustomPainter {
  const _Checks(this.a, this.b);
  final Color a, b;

  @override
  void paint(Canvas canvas, Size size) => paintChecks(canvas, size, a, b);

  @override
  bool shouldRepaint(_Checks old) => old.a != a || old.b != b;
}
