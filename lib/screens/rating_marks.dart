import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/models.dart';
import '../library/work_rating.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// The words for where an inherited rating came from.
String ratingSourceName(BuildContext c, String source) => switch (source) {
  'grimmory' => c.tr('app.work.rating_source_grimmory'),
  'audiobookshelf' => c.tr('app.work.rating_source_audiobookshelf'),
  _ => c.tr('app.work.rating_source_other'),
};

/// "4.5", "4.0": half stars as the number of stars.
String starsText(int halves) => (halves / 2).toStringAsFixed(1);

/// What the long-press on one mark says: whose rating it is, or where an inherited one came from.
String ratingTip(BuildContext c, ShownRating r, {required bool audio}) => r.own
    ? c.tr(audio ? 'app.work.rating_own_audio' : 'app.work.rating_own_book')
    : c.tr('app.work.rating_inherited', {
        'source': ratingSourceName(c, r.source),
        'stars': starsText(r.halves),
      });

/// The ratings of a work in a line: the book's as a star and the audiobook's as a headphone, each with its number. A
/// solid gold mark is the reader's own rating; a hollow grey one is inherited from Grimmory or Audiobookshelf, until the
/// reader rates the work. Pressing and holding a mark says which. A work with neither shows nothing.
class RatingMarks extends StatelessWidget {
  const RatingMarks({super.key, required this.details});

  final WorkDetails details;

  @override
  Widget build(BuildContext context) {
    final book = details.bookRating;
    final audio = details.audioShown;
    if (book == null && audio == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (book != null) _mark(context, book, audio: false),
        if (audio != null) _mark(context, audio, audio: true),
      ],
    );
  }

  Widget _mark(BuildContext context, ShownRating r, {required bool audio}) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final tip = ratingTip(context, r, audio: audio);
    final colour = r.own ? scheme.tertiary : scheme.onSurfaceVariant;
    return Tooltip(
      message: tip,
      triggerMode: TooltipTriggerMode.longPress,
      child: Semantics(
        label: '$tip, ${starsText(r.halves)}',
        child: ExcludeSemantics(
          child: Row(
            key: ValueKey('rating-mark-${audio ? 'audio' : 'book'}'),
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              Icon(
                audio ? Ti.headphones : (r.own ? Ti.starFilled : Ti.star),
                size: IconSizes.inline,
                color: colour,
              ),
              Text(
                starsText(r.halves),
                style: theme.labelMedium?.copyWith(
                  color: colour,
                  fontWeight: r.own ? FontWeight.w700 : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
