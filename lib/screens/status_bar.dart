import 'package:flutter/material.dart';

import '../library/models.dart';
import '../library/work_filters.dart';
import 'shelf_card.dart' show shelfStatusLabel;

/// The colour of a shelf state, the same on the phone and on the web page: blue in flight, green done, red given up,
/// amber held, and none for a work not started. Not the app's accent, which sits next to the error colour.
Color? workStateColor(BuildContext context, WorkState state) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (state) {
    WorkState.active =>
      dark ? const Color(0xFF6FA8E0) : const Color(0xFF2F6FB0),
    WorkState.finished =>
      dark ? const Color(0xFF7CC588) : const Color(0xFF2F6B3A),
    WorkState.abandoned =>
      dark ? const Color(0xFFEE8A8A) : const Color(0xFFB03A3A),
    WorkState.paused =>
      dark ? const Color(0xFFE9B84F) : const Color(0xFFB9810A),
    WorkState.notStarted => null,
  };
}

/// A strip under a cover that says where the reader is with the work, never drawn over the artwork: in flight it is a
/// bar filled to how far along they are, on a wash of its own colour; every settled state is solid; a work not started
/// has a plain line. Its words are for screen readers, so the colour is never the only signal.
class WorkStatusBar extends StatelessWidget {
  const WorkStatusBar({super.key, required this.work, this.width});

  final Work work;
  final double? width;

  static const height = 5.0;

  @override
  Widget build(BuildContext context) {
    final status = work.details.status;
    final state = workStateOf(status);
    final color = workStateColor(context, state);
    final line = Theme.of(context).colorScheme.outlineVariant;
    final fraction = (work.details.progress / 100).clamp(0.0, 1.0);
    final bar = ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
      child: SizedBox(
        height: height,
        width: width,
        child: color == null
            ? ColoredBox(color: line)
            : state == WorkState.active
            ? Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: color.withValues(alpha: 0.22)),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: ColoredBox(color: color),
                  ),
                ],
              )
            : ColoredBox(color: color),
      ),
    );
    return Semantics(
      label: shelfStatusLabel(context, status),
      child: ExcludeSemantics(child: bar),
    );
  }
}
