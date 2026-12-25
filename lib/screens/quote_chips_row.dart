import 'package:flutter/material.dart';

import '../library/models.dart';
import '../widgets/edge_fade_row.dart';
import '../library/quote_chips.dart';
import '../people/people_directory.dart';
import '../people/people_service.dart';
import 'person_screen.dart';
import '../l10n/l10n.dart';
import '../theme/elevation.dart';

/// The people on a quote as a row of chips that scrolls sideways rather than wrapping (as on the web, so a long name
/// never pushes the words down): the author of the book, and each character or speaker with the actor under their
/// name. Each is a button; pressing one hands back a [ChipFilter] for the name. Draws nothing for a quote with no one.
class QuoteChipsRow extends StatelessWidget {
  const QuoteChipsRow({
    super.key,
    required this.quote,
    required this.work,
    required this.onTap,
    this.dense = false,
    this.omitAuthor = false,
  });

  final Quote quote;
  final Work? work;
  final ValueChanged<ChipFilter> onTap;

  /// Leave out the author's pill: on the page of the work itself the author is already in the header, and naming
  /// one person twice on a card is noise.
  final bool omitAuthor;

  /// Smaller, for a list.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final chips = chipsFor(quote, work, omitAuthor: omitAuthor);
    if (chips.isEmpty) return const SizedBox.shrink();
    return EdgeFadeRow(
      padding: Elevation.room,
      children: [
        for (final c in chips)
          PersonChip(
            chip: c,
            dense: dense,
            onTap: () => pressChip(context, c, onTap),
          ),
      ],
    );
  }
}

/// What pressing a person does, on a chip or on a card's header: where the server's people are known it opens the
/// person's page (which can still filter the library); without them it filters at once. One function, so the two
/// places that draw a person behave alike.
void pressChip(
  BuildContext context,
  QuoteChip chip,
  ValueChanged<ChipFilter> onFilter,
) => PeopleServiceScope.of(context) == null
    ? onFilter(ChipFilter(chip.name))
    : openPersonPage(context, chip: chip, onFilter: onFilter);

/// The people credited on a work (its author, director ...) as pills with their portraits, in a row that scrolls
/// sideways. Pressing one opens the person's page where the server's people are known, or filters at once.
class CreatorPills extends StatelessWidget {
  const CreatorPills({
    super.key,
    required this.names,
    required this.onTap,
    this.what,
  });

  final List<String> names;

  /// What a screen reader calls these people ("Director" on a film's page).
  final String? what;
  final ValueChanged<ChipFilter> onTap;

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return const SizedBox.shrink();
    return EdgeFadeRow(
      padding: Elevation.room,
      children: [
        for (final n in names)
          PersonChip(
            chip: QuoteChip(ChipKind.author, n),
            what: what,
            onTap: () => PeopleServiceScope.of(context) == null
                ? onTap(ChipFilter(n))
                : openPersonPage(
                    context,
                    chip: QuoteChip(ChipKind.author, n),
                    onFilter: onTap,
                  ),
          ),
      ],
    );
  }
}

/// One chip: a circle with the name's first letter (in the place a portrait takes on the web), the name, and for a
/// character the actor under it. A button.
class PersonChip extends StatelessWidget {
  const PersonChip({
    super.key,
    required this.chip,
    required this.onTap,
    this.dense = false,
    this.whole = false,
    this.what,
  });

  final QuoteChip chip;
  final VoidCallback onTap;
  final bool dense;

  /// The name is printed whole, wrapping inside the chip, for a page where the reader is there to read it (a quote's
  /// own page, F-056). A row of chips that scrolls sideways under a card keeps one line and an honest ellipsis.
  final bool whole;

  /// What a screen reader calls this person, where the page names the field itself (a quote's "Speaker"); else the
  /// chip's own kind says it.
  final String? what;

  String get _initial {
    final t = chip.name.trim();
    return t.isEmpty ? '?' : t.characters.first.toUpperCase();
  }

  String get _what =>
      what ??
      switch (chip.kind) {
        ChipKind.author => tx('common.field.author.label'),
        ChipKind.character => tx('common.field.character.label'),
        ChipKind.speaker => tx('app.search.said_by'),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = dense ? 11.0 : 14.0;
    return Semantics(
      button: true,
      label: chip.actor.isEmpty
          ? context.tr('app.quote_chips.what_name', {
              'what': _what,
              'name': chip.name,
            })
          : context.tr('app.quote_chips.what_name_actor', {
              'what': _what,
              'name': chip.name,
              'actor': chip.actor,
            }),
      child: Tooltip(
        message: chip.actor.isEmpty
            ? chip.name
            : '${chip.name} — ${chip.actor}',
        child: Material(
          elevation: Elevation.of(context),
          shadowColor: Elevation.shadowOf(context),
          color: scheme.surfaceContainerHigh,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                4,
                dense ? 2 : 4,
                dense ? 10 : 14,
                dense ? 2 : 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PersonFace(
                    chip: chip,
                    radius: r,
                    fallback: CircleAvatar(
                      radius: r,
                      backgroundColor: switch (chip.kind) {
                        ChipKind.author => scheme.primaryContainer,
                        ChipKind.character => scheme.tertiaryContainer,
                        ChipKind.speaker => scheme.secondaryContainer,
                      },
                      child: Text(
                        _initial,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: switch (chip.kind) {
                            ChipKind.author => scheme.onPrimaryContainer,
                            ChipKind.character => scheme.onTertiaryContainer,
                            ChipKind.speaker => scheme.onSecondaryContainer,
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: ConstrainedBox(
                      // the room grows with the reader's text size, so a name that fits at one size is not cut at a
                      // larger one; past it the chip still ends in an honest ellipsis rather than overflowing the row.
                      // A whole name has the row's width, and wraps inside it.
                      constraints: BoxConstraints(
                        maxWidth: whole
                            ? double.infinity
                            : MediaQuery.textScalerOf(context)
                                  .scale(dense ? 160 : 220),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chip.name,
                            maxLines: whole ? null : 1,
                            overflow: whole ? null : TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                          if (chip.actor.isNotEmpty)
                            Text(
                              chip.actor,
                              maxLines: whole ? null : 1,
                              overflow: whole ? null : TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
