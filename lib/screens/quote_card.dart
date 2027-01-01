import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../library/models.dart';
import '../library/quote_text.dart';
import '../library/share_format.dart';
import '../theme/app_theme.dart';
import 'quote_form_screen.dart' show quoteColour;
import '../l10n/l10n.dart';
import '../text/text_direction.dart';
import '../text/soft_breaks.dart';

/// A quote drawn as a card: the words large, the translation under them, who and what it is from, and an
/// edge in the quote's own colour. No screen draws it, and only tests use it: the picture a reader shares or
/// saves is `SharePicture` (lib/share/share_picture.dart), which [captureCard] below turns into a PNG.
class QuoteCard extends StatelessWidget {
  const QuoteCard({
    super.key,
    required this.quote,
    required this.work,
    this.show,
  });

  final Quote quote;
  final Work? work;

  /// Which parts to draw, by the ids in `share_format.dart`. Null draws the words, the translation and the
  /// whole credit (what the quote screen shows).
  final Set<String>? show;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = show;
    final from = on == null
        ? quoteAttribution(quote, work)
        : shareCredit(quote, work, on);
    final showQuote = on == null || on.contains('quote');
    final showTranslation = on == null || on.contains('translation');
    final note = on != null && on.contains('note') ? quote.note.trim() : '';
    final tags = on != null && on.contains('tags') && quote.tags.isNotEmpty
        ? quote.tags.map((t) => '#$t').join(' ')
        : '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: scheme.surfaceContainerHigh,
        child: IntrinsicHeight(
          child: Row(
            // the colour bar stands on the side the words start at
            textDirection: textDirectionOf(
              quote.text,
              language: quote.language,
            ),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 8, color: quoteColour(quote.color)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showQuote)
                        quoteMeasure(
                          context,
                          24,
                          LibraryText(
                            quote.text.trim(),
                            language: quote.language,
                            marks: (t) =>
                                context.tr('app.anthologies.trim', {'trim': t}),
                            style: quoteStyle(
                              context,
                              size: 24,
                              height: 1.4,
                              weight: FontWeight.w500,
                              language: quote.language,
                            ),
                          ),
                        ),
                      if (showTranslation &&
                          quote.translation.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        LibraryText(
                          quote.translation.trim(),
                          style: quoteStyle(
                            context,
                            size: 17,
                            color: scheme.onSurfaceVariant,
                            style: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (from.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          context.tr('app.anthologies.from', {'from': from}),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          note,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        BreakableText(
                          tags,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The picture of what [key]'s [RepaintBoundary] is showing, as a PNG about [width] pixels wide. Null when
/// it is not on screen (nothing to draw).
Future<Uint8List?> captureCard(GlobalKey key, {double width = 1080}) async {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderRepaintBoundary || !box.hasSize || box.size.width == 0) {
    return null;
  }
  final image = await box.toImage(pixelRatio: width / box.size.width);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
