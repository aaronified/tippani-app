import 'package:flutter/material.dart';

import '../text/text_direction.dart';
import '../theme/material_surface.dart';
import 'large_text.dart';

/// One row of a list, on a card of its own: the app's [SurfaceCard] round a [ListTile], so the Downloads lists, the
/// listening history and the Audiobookshelf browser draw their rows alike and on one edge (#332).
class RowCard extends StatelessWidget {
  const RowCard({
    super.key,
    required this.child,
    this.buttonAtEnd = false,
    this.color,
  });

  /// From the screen's edge to the card's.
  static const double edge = 16;

  /// From the card's edge to what is on it.
  static const double inner = 12;

  /// Where a row's picture starts: a line that stands over the rows (a heading, a total) starts here too.
  static const double textEdge = edge + inner;

  /// The row: a [ListTile], which takes the card's padding from the theme this puts round it.
  final Widget child;

  /// An icon button ends the row. It has room of its own round its glyph, so the card leaves it less.
  final bool buttonAtEnd;

  /// The card's colour, for a row that is chosen.
  final Color? color;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: color,
    margin: const EdgeInsets.symmetric(horizontal: edge, vertical: 4),
    child: ListTileTheme.merge(
      contentPadding: EdgeInsetsDirectional.fromSTEB(
        inner,
        4,
        buttonAtEnd ? 4 : inner,
        4,
      ),
      horizontalTitleGap: inner,
      child: child,
    ),
  );
}

/// A heading over a group of [RowCard]s: small spaced capitals, starting where the rows' pictures do.
class RowGroupHeading extends StatelessWidget {
  const RowGroupHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      // starts where the rows' pictures do, and runs to the cards' far edge, so a long source name keeps its line
      padding: const EdgeInsets.fromLTRB(RowCard.textEdge, 16, RowCard.edge, 4),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          letterSpacing: 0.8,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A row of a picture, a name and what is known of it. Where large text would split a word of the name in the column
/// between the picture and the row's end ("Extraordi / narily"), those two stand over the words, which then have the
/// row's width, as on a shelf card (ADR-0142, ADR-0149).
class NamedTile extends StatelessWidget {
  const NamedTile({
    super.key,
    required this.name,
    required this.picture,
    required this.pictureWidth,
    required this.subtitle,
    this.end,
    this.endIsButton = false,
    this.endWidth,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });

  final String name;
  final Widget picture;
  final double pictureWidth;
  final Widget subtitle;

  /// What ends the row: a glyph, or with [endIsButton] a button, which has the room a finger needs.
  final Widget? end;
  final bool endIsButton;

  /// How wide [end] is, where it is neither a glyph nor a button.
  final double? endWidth;

  final bool selected;
  final VoidCallback? onTap, onLongPress;

  /// Whether the longest word of [name] has no room between the picture and the end of a row [width] wide.
  bool _splits(BuildContext context, double width) {
    final theme = ListTileTheme.of(context);
    final padding =
        theme.contentPadding?.resolve(Directionality.of(context)).horizontal ??
        40;
    final gap = theme.horizontalTitleGap ?? 16;
    final scaler = MediaQuery.textScalerOf(context);
    final ending = end == null
        ? 0.0
        : gap +
              (endWidth ??
                  (endIsButton ? 48 : IconTheme.of(context).size ?? 24));
    final room = width - padding - pictureWidth - gap - ending;
    final style = DefaultTextStyle.of(context).style
        .merge(theme.titleTextStyle ?? Theme.of(context).textTheme.titleMedium);
    for (final word in name.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        // a word with no letter ("13", "&") has no direction of its own
        textDirection: textDirectionOf(word) ?? Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final wide = painter.width > room;
      painter.dispose();
      if (wide) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final over = isLargeText(context) && _splits(context, box.maxWidth);
      final title = LibraryText(name);
      return ListTile(
        leading: over ? null : picture,
        title: over
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [picture, const Spacer(), ?end]),
                  const SizedBox(height: 12),
                  title,
                ],
              )
            : title,
        subtitle: subtitle,
        trailing: over ? null : end,
        selected: selected,
        onTap: onTap,
        onLongPress: onLongPress,
      );
    },
  );
}
