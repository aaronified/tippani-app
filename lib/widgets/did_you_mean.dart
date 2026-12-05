import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// The two lines under a search that found nothing as typed but found something once its slips were mended:
/// "Showing results for [demon]" and "Search instead for [demkn]". Both words are pressable. The mended one puts
/// itself in the box; the typed one asks for the search exactly as typed.
class DidYouMean extends StatelessWidget {
  const DidYouMean({
    super.key,
    required this.corrected,
    required this.typed,
    required this.onUseCorrected,
    required this.onKeepTyped,
  });

  final String corrected;
  final String typed;
  final VoidCallback onUseCorrected;
  final VoidCallback onKeepTyped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget line(String lead, String word, VoidCallback onTap, bool bold) =>
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$lead '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: InkWell(
                    onTap: onTap,
                    child: Text(
                      word,
                      style: TextStyle(
                        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            context.tr('app.search.showing_results_for'),
            corrected,
            onUseCorrected,
            true,
          ),
          line(
            context.tr('app.search.search_instead_for'),
            typed,
            onKeepTyped,
            false,
          ),
        ],
      ),
    );
  }
}
