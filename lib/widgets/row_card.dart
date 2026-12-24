import 'package:flutter/material.dart';

import '../theme/material_surface.dart';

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
