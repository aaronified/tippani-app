import 'package:flutter/material.dart';

import '../detail/anchored_popup.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// A small info dot beside a name. Pressing it opens [title] and [body] in the app's anchored popup. It is read only.
class InfoDot extends StatelessWidget {
  const InfoDot({super.key, required this.title, required this.body});

  /// The popup's heading, and what the dot is called.
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchor) => IconButton(
      tooltip: title,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: EdgeInsets.zero,
      icon: Icon(
        Ti.infoCircle,
        size: IconSizes.inline,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onPressed: () => showAnchoredPopup<void>(
        anchor,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: 8),
              Text(body),
            ],
          ),
        ),
      ),
    ),
  );
}
