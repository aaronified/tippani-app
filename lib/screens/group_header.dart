import 'package:flutter/material.dart';

import '../theme/tabler.dart';

/// The heading of a group of works or quotes: its title, how many are in it, and a chevron that turns when it is
/// folded. A tap folds or unfolds the group; the caller keeps which groups are folded and hides their rows.
class GroupHeader extends StatelessWidget {
  const GroupHeader({
    super.key,
    required this.title,
    required this.count,
    required this.collapsed,
    required this.onToggle,
    this.leading,
    this.trailing,
  });

  final String title;

  /// The number shown beside the title; null shows none.
  final int? count;
  final bool collapsed;
  final VoidCallback onToggle;
  final Widget? leading;

  /// A button beside the count (adding to this group).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            if (count != null)
              Text(
                '$count',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ?trailing,
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: collapsed ? -0.25 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(
                Ti.chevronDown,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
