import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'anchored_popup.dart';

/// The words for why Grimmory holds only a nearest form of a field, one token per reason the server names (ADR-0117).
/// A reason this app does not know says the generic one rather than nothing, as the web does.
String grimmoryLimitSentence(BuildContext context, String why) => switch (why) {
  'range' => context.tr('app.work.grimmory_limited_range'),
  'length' => context.tr('app.work.grimmory_limited_length'),
  'circa' => context.tr('app.work.grimmory_limited_circa'),
  'precision' => context.tr('app.work.grimmory_limited_precision'),
  _ => context.tr('app.work.grimmory_limited_server'),
};

/// A small info dot beside a field's name, drawn only where Grimmory holds a nearest form of the value. Pressing it opens
/// the reason in the app's anchored popup. It is read only: nothing here changes the work or what syncs.
class LimitDot extends StatelessWidget {
  const LimitDot({super.key, required this.field, required this.why});

  /// The field's name as the row prints it ("Year").
  final String field;
  final String why;

  @override
  Widget build(BuildContext context) {
    final title = context.tr('app.work.grimmory_limited_title', {'x': field});
    return Builder(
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
                Text(grimmoryLimitSentence(ctx, why)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row's label with the dot beside it when [why] is set.
class LimitedLabel extends StatelessWidget {
  const LimitedLabel({super.key, required this.label, this.why, this.style});
  final String label;
  final String? why;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: style);
    if (why == null) return text;
    return Row(
      children: [
        Flexible(child: text),
        LimitDot(field: label, why: why!),
      ],
    );
  }
}
