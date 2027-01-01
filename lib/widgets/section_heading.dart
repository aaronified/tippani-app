import 'package:flutter/material.dart';

/// Whether [text] is written in a script that has no capital letters (Bengali, Devanagari and the scripts after
/// them), so "in capitals" cannot be how it is marked as a heading.
bool hasNoCapitals(String text) =>
    text.runes.any((r) => (r >= 0x0900 && r < 0x1E00) || r >= 0x2E80);

/// [text] as a heading says it: in capitals where its script has them, and as written where it has none. A Latin
/// name inside Bengali words ("KOReader সেটআপ") is left as written too, or it alone would shout.
String inCapitals(String text) =>
    hasNoCapitals(text) ? text : text.toUpperCase();

/// [base], the style of small spaced capitals, for [text]: a script with no capitals is set two sizes larger and
/// unspaced, since small print was only readable as a heading because it was in capitals.
TextStyle? capitalsStyle(TextStyle? base, String text) =>
    base == null || !hasNoCapitals(text)
    ? base
    : base.copyWith(fontSize: (base.fontSize ?? 12) + 2, letterSpacing: 0);

/// The one style of a heading on Home: small, bold, spaced letters in the accent colour. The page's own sections and
/// the parts of its cards all wear it. Given the heading's [text], it answers a script with no capitals.
TextStyle? headingStyle(BuildContext context, [String text = '']) {
  final theme = Theme.of(context);
  return capitalsStyle(
    theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    ),
    text,
  );
}

/// The heading over one section of Home (Continue listening, On this day, Favourites): the title in capitals, how many
/// at the far end where there is a count, and the same room above and below wherever it stands.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.count, this.countIcon});

  final String title;
  final String? count;

  /// The app's glyph for what [count] counts, drawn before the figure; never a character typed into the count.
  final IconData? countIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(inCapitals(title), style: headingStyle(context, title)),
          ),
          if (count != null && countIcon != null) ...[
            ExcludeSemantics(
              child: Icon(
                countIcon,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
          ],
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
