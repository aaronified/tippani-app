import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import '../../widgets/large_text.dart';
import '../admin_widgets.dart' show say;

/// One tool on a [TileCard]: its glyph over its name, one press to it.
class HubTile extends StatelessWidget {
  const HubTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.whyNot,
    this.badge,
    this.badgeSays,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Why it cannot be pressed now: it is greyed, and pressing it says this.
  final String? whyNot;

  /// What waits behind it, and the same in words for a screen reader.
  final String? badge;
  final String? badgeSays;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final off = whyNot != null;
    final count = off ? null : badge;
    final dot = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: off
            ? scheme.onSurface.withValues(alpha: 0.08)
            : scheme.secondaryContainer,
      ),
      child: Icon(
        icon,
        color: off ? theme.disabledColor : scheme.onSecondaryContainer,
      ),
    );
    return Semantics(
      button: true,
      enabled: !off,
      label: [label, ?whyNot, ?(count == null ? null : badgeSays)].join(', '),
      excludeSemantics: true,
      onTap: off ? () => say(context, whyNot!) : onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: off ? () => say(context, whyNot!) : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              count == null ? dot : Badge(label: Text(count), child: dot),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: off ? theme.disabledColor : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A part of Settings used often: its name, the way to all of it, and its tools four to a row (two at large text).
class TileCard extends StatelessWidget {
  const TileCard({
    super.key,
    required this.title,
    required this.tiles,
    this.onAll,
  });

  final String title;
  final List<Widget> tiles;

  /// Opens the whole part; null where the tiles are all of it.
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final across = isLargeText(context) ? 2 : 4;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SurfaceCard(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onAll,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(title, style: theme.textTheme.titleMedium),
                      ),
                      if (onAll != null) ...[
                        Text(
                          context.tr('app.hub.all'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: muted,
                          ),
                        ),
                        Icon(Ti.chevronRight, color: muted),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                children: [
                  for (var at = 0; at < tiles.length; at += across)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = at; i < at + across; i++)
                          Expanded(
                            child: i < tiles.length
                                ? tiles[i]
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
