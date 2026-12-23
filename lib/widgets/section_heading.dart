import 'package:flutter/material.dart';

/// The one style of a heading on Home: small, bold, spaced letters in the accent colour. The page's own sections and
/// the parts of its cards all wear it.
TextStyle? headingStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.labelMedium?.copyWith(
    color: theme.colorScheme.primary,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  );
}

/// The heading over one section of Home (Continue listening, On this day, Favourites): the title in capitals, how many
/// at the far end where there is a count, and the same room above and below wherever it stands.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.count});

  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(title.toUpperCase(), style: headingStyle(context)),
          ),
          if (count != null)
            Text(
              count!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
