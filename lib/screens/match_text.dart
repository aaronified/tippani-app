import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/search_match.dart';
import '../text/text_direction.dart';

/// The mark drawn behind the letters a search matched, from the theme so it reads in light and dark.
TextStyle matchMark(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return TextStyle(
    backgroundColor: scheme.primary.withValues(alpha: 0.32),
    color: scheme.onSurface,
  );
}

/// [text] with every occurrence of [query] marked. With no query it is a plain [Text]. Either way it reads in its own
/// direction ([textDirectionOf]), [language] being the quote's where there is one.
Widget matchText(
  BuildContext context,
  String text,
  String query, {
  TextStyle? style,
  int? maxLines,
  TextOverflow? overflow,
  String language = '',
}) {
  final d = textDirectionOf(text, language: language);
  return OwnDirection(
    direction: d,
    child: query.trim().isEmpty
        ? Text(
            text,
            style: style,
            maxLines: maxLines,
            overflow: overflow,
            textDirection: d,
            textAlign: TextAlign.start,
          )
        : Text.rich(
            TextSpan(
              children: highlighted(text, query, style, matchMark(context)),
            ),
            style: style,
            maxLines: maxLines,
            overflow: overflow,
            textDirection: d,
            textAlign: TextAlign.start,
          ),
  );
}

/// The one line under a result that says where its match is, when the card does not show that place: the field's
/// name, then the piece of it around the match, marked.
class MatchLineText extends StatelessWidget {
  const MatchLineText({
    super.key,
    required this.line,
    required this.query,
    this.style,
  });

  final MatchLine line;
  final String query;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base =
        style ??
        theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${context.tr(line.field.labelKey)} ',
            style: base?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          ...highlighted(line.snippet, query, base, matchMark(context)),
        ],
      ),
      style: base,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
