import 'package:flutter/material.dart';

/// A button whose press waits on a server. While [busy] it spins beside its own word and [busyLabel] is said next to it,
/// so a slow answer is not taken for a press that did nothing. It is not greyed (ADR-0041): the screen ignores a second
/// press.
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.busy,
    required this.onPressed,
    required this.label,
    required this.busyLabel,
    this.outlined = false,
  });

  final bool busy;
  final VoidCallback onPressed;
  final String label;
  final String busyLabel;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final child = !busy
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: outlined
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(label)),
            ],
          );
    final button = outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        button,
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text(busyLabel, style: theme.textTheme.bodyMedium),
          ),
      ],
    );
  }
}
