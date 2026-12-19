import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../detail/anchored_popup.dart';
import '../library/models.dart';
import '../library/era_bands.dart';
import '../library/work_filters.dart';
import '../library/work_rating.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'status_bar.dart';
import 'work_form_screen.dart' show workKindLabel;
import '../theme/elevation.dart';
import '../widgets/edge_fade_row.dart';

/// What a shelf calls its works where it counts them: books on the Library, titles on the Catalogue, and works only
/// where the two are mixed. Home's two tiles say the same two words, so a count reads the same on both screens.
enum ShelfNoun {
  works,
  books,
  titles;

  /// "12 books".
  String count(int n) => switch (this) {
    works => countWords('work', n),
    books => countWords('book', n),
    titles => countWords('title', n),
  };

  /// "3 of 12 books", while a filter hides some.
  String ofTotal(int n, int total) => tx(
    switch (this) {
      works => 'app.works_view.n_of_total_works',
      books => 'app.works_view.n_of_total_books',
      titles => 'app.works_view.n_of_total_titles',
    },
    {'n': n, 'total': total},
  );

  /// The sheet's button: "Show 3 books".
  String show(int n) => trn(switch (this) {
    works => 'app.filters.show',
    books => 'app.filters.show_books',
    titles => 'app.filters.show_titles',
  }, n);

  /// The line over an empty shelf.
  String get nothingMatches => tx(switch (this) {
    works => 'app.filters.nothing_matches',
    books => 'app.filters.nothing_matches_books',
    titles => 'app.filters.nothing_matches_titles',
  });
}

/// The words and parts of the filters on the Library and Catalogue screens (ADR-0074): a row of ready-made lenses, a
/// dock of buttons that each open one filter, the chips of what is set, and one sheet with every filter in it.

/// The kinds the Catalogue's Kind filter offers; a book is the Library's.
const catalogueKinds = [WorkKind.film, WorkKind.show, WorkKind.game];

/// The words for a form. The file types are names, not words: they are the same in every language.
String _formLabel(BuildContext c, WorkForm f) => switch (f) {
  WorkForm.audio => c.tr('app.filters.form_audio'),
  WorkForm.file => c.tr('app.filters.form_file'),
  WorkForm.notesOnly => c.tr('app.filters.form_notes_only'),
  WorkForm.epub => 'EPUB',
  WorkForm.pdf => 'PDF',
  WorkForm.cbx => 'CBX',
  WorkForm.mobi => 'MOBI',
  WorkForm.azw3 => 'AZW3',
  WorkForm.fb2 => 'FB2',
};

String _scopeLabel(BuildContext c, RatingScope s) => switch (s) {
  RatingScope.any => c.tr('app.filters.rating_scope_any'),
  RatingScope.book => c.tr('app.filters.rating_scope_book'),
  RatingScope.audio => c.tr('app.filters.rating_scope_audio'),
  RatingScope.community => c.tr('app.filters.rating_scope_community'),
};

/// The forms the File type filter offers, in order: audio; each named file type the library has (or the filter holds);
/// a book file of no named type where one exists, or where no work has a named type at all (the wording from before the
/// server named them); and notes only.
List<WorkForm> offeredForms(WorkTally t, WorkFilters f) {
  bool shown(WorkForm v) => t.formsPresent.contains(v) || f.forms.contains(v);
  final named = [
    for (final v in bookFileForms)
      if (shown(v)) v,
  ];
  return [
    WorkForm.audio,
    ...named,
    if (shown(WorkForm.file) || named.isEmpty) WorkForm.file,
    WorkForm.notesOnly,
  ];
}

String _stateLabel(BuildContext c, WorkState s, {required bool catalogue}) =>
    switch (s) {
      WorkState.active =>
        catalogue
            ? c.tr('app.filters.state_active_screen')
            : c.tr('app.filters.state_active_book'),
      WorkState.paused => c.tr('app.filters.state_paused'),
      WorkState.notStarted => c.tr('app.filters.state_not_started'),
      WorkState.finished => c.tr('app.filters.state_finished'),
      WorkState.abandoned => c.tr('app.filters.state_abandoned'),
    };

/// A band's heading: the four coarse eras by name with their years in brackets, a century or decade as "1800s", and
/// any other stretch (a few thin centuries joined) by its years.
String eraLabel(BuildContext c, EraBand e) {
  if (e.isNoYear) return c.tr('app.filters.era_no_year');
  if (e == EraBand.ancient) return c.tr('app.filters.era_ancient');
  if (e == EraBand.medieval) return c.tr('app.filters.era_medieval');
  if (e == EraBand.earlyModern) return c.tr('app.filters.era_early_modern');
  if (e == EraBand.modern) return c.tr('app.filters.era_modern');
  final whole = e.lo > 0 && e.lo % 10 == 0;
  if (whole && (e.hi - e.lo == 99 || e.hi - e.lo == 9)) {
    return c.tr('app.filters.era_decade', {'year': e.lo});
  }
  if (e.hi < 0) {
    return c.tr('app.filters.era_range_bce', {'from': -e.lo, 'to': -e.hi});
  }
  if (e.lo < 0) {
    return c.tr('app.filters.era_range_bce_ce', {'from': -e.lo, 'to': e.hi});
  }
  return c.tr('app.filters.era_range', {'from': e.lo, 'to': e.hi});
}

String _ratingLabel(BuildContext c, WorkRatingFloor r) => switch (r) {
  WorkRatingFloor.any => c.tr('app.filters.rating_any'),
  WorkRatingFloor.three => c.tr('app.filters.rating_3'),
  WorkRatingFloor.threeHalf => c.tr('app.filters.rating_3_5'),
  WorkRatingFloor.four => c.tr('app.filters.rating_4'),
  WorkRatingFloor.fourHalf => c.tr('app.filters.rating_4_5'),
  WorkRatingFloor.unrated => c.tr('app.filters.rating_none'),
};

String _lensTitle(BuildContext c, WorkLens l) => switch (l) {
  WorkLens.readingNow => c.tr('app.filters.lens_reading_now'),
  WorkLens.audiobooks => c.tr('app.filters.lens_audiobooks'),
  WorkLens.notesOnly => c.tr('app.filters.lens_notes_only'),
  WorkLens.wellRatedUnread => c.tr('app.filters.lens_well_rated_unread'),
  WorkLens.watchingNow => c.tr('app.filters.lens_watching_now'),
  WorkLens.unwatched => c.tr('app.filters.lens_unwatched'),
  WorkLens.highlyRated => c.tr('app.filters.lens_highly_rated'),
};

String _lensNote(BuildContext c, WorkLens l) => switch (l) {
  WorkLens.readingNow => c.tr('app.filters.lens_reading_now_note'),
  WorkLens.audiobooks => c.tr('app.filters.lens_audiobooks_note'),
  WorkLens.notesOnly => c.tr('app.filters.lens_notes_only_note'),
  WorkLens.wellRatedUnread => c.tr('app.filters.lens_well_rated_unread_note'),
  WorkLens.watchingNow => c.tr('app.filters.lens_watching_now_note'),
  WorkLens.unwatched => c.tr('app.filters.lens_unwatched_note'),
  WorkLens.highlyRated => c.tr('app.filters.lens_highly_rated_note'),
};

String _facetTitle(BuildContext c, WorkFacet f, {required bool catalogue}) =>
    switch (f) {
      WorkFacet.form => c.tr('app.filters.facet_form'),
      WorkFacet.kind => c.tr('app.filters.facet_kind'),
      WorkFacet.state => c.tr('app.filters.facet_state'),
      WorkFacet.era => c.tr('app.filters.facet_era'),
      WorkFacet.rating => c.tr('app.filters.facet_rating'),
    };

/// The facets a screen offers, in the order of the dock and the sheet: the Library has file type, the Catalogue kind.
List<WorkFacet> facetsOf({required bool catalogue}) => [
  if (catalogue) WorkFacet.kind else WorkFacet.form,
  WorkFacet.state,
  WorkFacet.era,
  WorkFacet.rating,
];

int _choicesIn(WorkFilters f, WorkFacet facet) => switch (facet) {
  WorkFacet.form => f.forms.length,
  WorkFacet.state => f.states.length,
  WorkFacet.era => f.eras.length,
  WorkFacet.kind => f.kinds.length,
  WorkFacet.rating => f.rating == WorkRatingFloor.any ? 0 : 1,
};

/// A row of ready-made filters. A lens is on while the filters are exactly its own; pressing it again clears them.
class WorkLensRow extends StatelessWidget {
  const WorkLensRow({
    super.key,
    required this.catalogue,
    required this.filters,
    required this.onChanged,
  });

  final bool catalogue;
  final WorkFilters filters;
  final ValueChanged<WorkFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return EdgeFadeRow(
      padding: Elevation.room,
      children: [
        for (final lens in WorkLens.of(catalogue: catalogue))
          Builder(
            builder: (context) {
              final on = filters == lens.filters;
              final fg = on ? scheme.onPrimary : scheme.onSurface;
              return Material(
                color: on ? scheme.primary : scheme.surfaceContainerHighest,
                elevation: Elevation.of(context),
                shadowColor: Elevation.shadowOf(context),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: ValueKey('works-lens-${lens.name}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onChanged(lens.pressed(filters)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Semantics(
                      selected: on,
                      button: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _lensTitle(context, lens),
                            style: text.labelLarge?.copyWith(color: fg),
                          ),
                          Text(
                            _lensNote(context, lens),
                            style: text.labelSmall?.copyWith(
                              color: on
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// The buttons under the lenses: Filters, which opens the sheet, and one for each filter, which opens the sheet at it.
/// A number shows how many choices are made in it.
class WorkFilterDock extends StatelessWidget {
  const WorkFilterDock({
    super.key,
    required this.catalogue,
    required this.filters,
    required this.onOpen,
  });

  final bool catalogue;
  final WorkFilters filters;

  /// Opens the sheet when [facet] is null (the Filters button) and a dropdown of that one filter, under [anchor], when it
  /// is given.
  final void Function(BuildContext anchor, WorkFacet? facet) onOpen;

  @override
  Widget build(BuildContext context) {
    // The Filters button leads the row: it is the button that opens the full set, so it is never under the fade.
    return EdgeFadeRow(
      padding: Elevation.room,
      children: [
        _DockButton(
          key: const ValueKey('works-filters'),
          icon: Ti.filter,
          label: context.tr('app.filters.dock_filters'),
          count: filters.choices,
          onTap: (c) => onOpen(c, null),
        ),
        for (final f in facetsOf(catalogue: catalogue))
          _DockButton(
            key: ValueKey('works-dock-${f.name}'),
            label: _facetTitle(context, f, catalogue: catalogue),
            count: _choicesIn(filters, f),
            onTap: (c) => onOpen(c, f),
          ),
      ],
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    super.key,
    required this.label,
    required this.count,
    required this.onTap,
    this.icon,
  });

  final String label;
  final int count;
  final void Function(BuildContext anchor) onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = count > 0;
    return Builder(
      // a raised pill, filled like a chip: a see-through one could not carry a shadow
      builder: (anchor) => Material(
        color: on ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
        elevation: Elevation.of(context),
        shadowColor: Elevation.shadowOf(context),
        shape: StadiumBorder(
          side: BorderSide(color: on ? scheme.primary : scheme.outlineVariant),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => onTap(anchor),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (icon != null) Icon(icon, size: IconSizes.inline),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: on
                          ? scheme.onSecondaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                  if (on)
                    Container(
                      key: const ValueKey('dock-badge'),
                      constraints: const BoxConstraints(minWidth: 18),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$count',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: scheme.onPrimary),
                      ),
                    )
                  else if (icon == null)
                    const Icon(Ti.chevronDown, size: IconSizes.inline),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chip for each choice made; its cross drops that one choice. [keyPrefix] tells one set of chips from another on
/// screen at once (the strip behind a sheet, and the sheet's own).
List<Widget> workFilterChips(
  BuildContext context,
  bool catalogue,
  WorkFilters filters,
  ValueChanged<WorkFilters> onChanged, {
  String keyPrefix = 'works-chip',
}) {
  Widget chip(String key, String label, WorkFilters without) => InputChip(
    key: ValueKey('$keyPrefix-$key'),
    label: Text(label),
    visualDensity: VisualDensity.compact,
    onDeleted: () => onChanged(without),
    deleteIcon: const Icon(Ti.x, size: IconSizes.inline),
    deleteButtonTooltipMessage: context.tr('app.filters.remove_one'),
  );
  return [
    for (final v in filters.forms)
      chip('form-${v.name}', _formLabel(context, v), filters.toggleForm(v)),
    for (final v in filters.kinds)
      chip('kind-${v.name}', workKindLabel(v), filters.toggleKind(v)),
    for (final v in filters.states)
      chip(
        'state-${v.name}',
        _stateLabel(context, v, catalogue: catalogue),
        filters.toggleState(v),
      ),
    for (final v in filters.eras)
      chip('era-${v.key}', eraLabel(context, v), filters.toggleEra(v)),
    if (filters.rating != WorkRatingFloor.any)
      chip(
        'rating',
        filters.ratingScope == RatingScope.any
            ? _ratingLabel(context, filters.rating)
            : context.tr('app.filters.rating_scoped', {
                'scope': _scopeLabel(context, filters.ratingScope),
                'rating': _ratingLabel(context, filters.rating),
              }),
        filters.copyWith(rating: WorkRatingFloor.any),
      ),
  ];
}

/// The choices made, as chips that wrap; see [workFilterChips].
class WorkFilterChips extends StatelessWidget {
  const WorkFilterChips({
    super.key,
    required this.catalogue,
    required this.filters,
    required this.onChanged,
  });

  final bool catalogue;
  final WorkFilters filters;
  final ValueChanged<WorkFilters> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: workFilterChips(
      context,
      catalogue,
      filters,
      onChanged,
      keyPrefix: 'sheet-chip',
    ),
  );
}

/// How many works are shown, a chip for each choice made (press its cross to drop it), and Clear all. It is on the
/// screen whenever anything is chosen, so a short list never looks like a missing library.
class WorkFilterStrip extends StatelessWidget {
  const WorkFilterStrip({
    super.key,
    required this.catalogue,
    required this.filters,
    required this.shown,
    required this.total,
    required this.onChanged,
    this.noun = ShelfNoun.works,
  });

  final bool catalogue;
  final ShelfNoun noun;
  final WorkFilters filters;
  final int shown, total;
  final ValueChanged<WorkFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            filters.isEmpty && shown == total
                ? noun.count(shown)
                : noun.ofTotal(shown, total),
            key: const ValueKey('works-count'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          ...workFilterChips(context, catalogue, filters, onChanged),
          if (!filters.isEmpty)
            TextButton(
              key: const ValueKey('works-clear'),
              onPressed: () => onChanged(WorkFilters.none),
              child: Text(context.tr('app.filters.clear_all')),
            ),
        ],
      ),
    );
  }
}

/// Opens the sheet with every filter. Each press changes the screen behind at once ([onChanged]); the button at the
/// foot says how many works that gives and closes the sheet. [focus] scrolls to one filter.
Future<void> showWorkFilterSheet(
  BuildContext context, {
  required List<Work> works,
  required WorkFormSets sets,
  required WorkFilters filters,
  required bool catalogue,
  required ValueChanged<WorkFilters> onChanged,
  WorkFacet? focus,
  ShelfNoun noun = ShelfNoun.works,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => WorkFilterSheet(
    works: works,
    sets: sets,
    initial: filters,
    catalogue: catalogue,
    onChanged: onChanged,
    focus: focus,
    noun: noun,
  ),
);

/// One filter as a dropdown under its button on the dock: its choices, Clear, and the button that says how many works it
/// gives. The press changes the screen behind at once, as in the sheet.
Future<void> showWorkFilterDropdown(
  BuildContext anchor, {
  required List<Work> works,
  required WorkFormSets sets,
  required WorkFilters filters,
  required bool catalogue,
  required ValueChanged<WorkFilters> onChanged,
  required WorkFacet facet,
  ShelfNoun noun = ShelfNoun.works,
}) => showAnchoredPopup<void>(
  anchor,
  width: 340,
  builder: (context) => Material(
    elevation: Elevation.of(context, Lift.overlay),
    shadowColor: Elevation.shadowOf(context),
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: WorkFilterSheet(
      works: works,
      sets: sets,
      initial: filters,
      catalogue: catalogue,
      onChanged: onChanged,
      only: facet,
      noun: noun,
    ),
  ),
);

/// The filters as one sheet; see [showWorkFilterSheet].
class WorkFilterSheet extends StatefulWidget {
  const WorkFilterSheet({
    super.key,
    required this.works,
    required this.sets,
    required this.initial,
    required this.catalogue,
    required this.onChanged,
    this.focus,
    this.only,
    this.noun = ShelfNoun.works,
  });

  final List<Work> works;
  final WorkFormSets sets;
  final WorkFilters initial;
  final bool catalogue;
  final ShelfNoun noun;
  final ValueChanged<WorkFilters> onChanged;
  final WorkFacet? focus;

  /// Draws this one filter, as a dropdown does, instead of all of them.
  final WorkFacet? only;

  @override
  State<WorkFilterSheet> createState() => _WorkFilterSheetState();
}

class _WorkFilterSheetState extends State<WorkFilterSheet> {
  late WorkFilters _f = widget.initial;
  WorkTally? _tally;
  WorkFilters? _tallyFor;
  final _keys = {for (final f in WorkFacet.values) f: GlobalKey()};

  @override
  void initState() {
    super.initState();
    final focus = widget.focus;
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _keys[focus]?.currentContext;
        if (c != null) {
          Scrollable.ensureVisible(c, duration: Duration.zero);
        }
      });
    }
  }

  WorkTally get _counts {
    if (_tally == null || _tallyFor != _f) {
      _tally = _f.tally(widget.works, widget.sets);
      _tallyFor = _f;
    }
    return _tally!;
  }

  void _set(WorkFilters f) {
    setState(() => _f = f);
    widget.onChanged(f);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = _counts;
    final catalogue = widget.catalogue;
    final only = widget.only;
    final facets = only != null ? [only] : facetsOf(catalogue: catalogue);
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final total = widget.works.length;
    final scheme = theme.colorScheme;

    Widget footer() => Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        only != null ? 12 : 20,
        12,
        only != null ? 12 : 20,
        only != null ? 12 : 16,
      ),
      child: Row(
        spacing: 10,
        children: [
          OutlinedButton(
            key: const ValueKey('filter-clear'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(88, 48),
              shape: const StadiumBorder(),
            ),
            onPressed: _f.isEmpty ? null : () => _set(WorkFilters.none),
            child: Text(context.tr('app.filters.clear')),
          ),
          Expanded(
            child: SizedBox(
              height: 48,
              child: FilledButton(
                key: const ValueKey('filter-show'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  widget.noun.show(counts.kept),
                  key: const ValueKey('filter-show-text'),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (only != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: KeyedSubtree(
                key: _keys[only],
                child: _section(context, only, counts, heading: true),
              ),
            ),
          ),
          footer(),
        ],
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // the header: what the filters give now, in large type, and each one set as a chip that drops it
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    context.tr('app.filters.sheet_title'),
                    style: theme.textTheme.titleLarge,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: 8,
                    children: [
                      Text(
                        '${counts.kept}',
                        key: const ValueKey('filter-count'),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        context.tr('app.filters.of_total', {'total': total}),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (!_f.isEmpty)
                    WorkFilterChips(
                      catalogue: catalogue,
                      filters: _f,
                      onChanged: _set,
                    ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < facets.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : Border(
                                  top: BorderSide(color: scheme.outlineVariant),
                                ),
                        ),
                        child: KeyedSubtree(
                          key: _keys[facets[i]],
                          child: _section(
                            context,
                            facets[i],
                            counts,
                            heading: true,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            footer(),
          ],
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context,
    WorkFacet facet,
    WorkTally t, {
    bool heading = true,
  }) {
    final theme = Theme.of(context);
    final catalogue = widget.catalogue;
    Widget option({
      required String id,
      required String label,
      required int count,
      required bool on,
      required VoidCallback onTap,
      Widget? lead,
    }) => FilterChip(
      key: ValueKey('filter-$id'),
      selected: on,
      showCheckmark: false,
      avatar: lead,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Text(label),
          Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      onSelected: (_) => onTap(),
    );

    final body = switch (facet) {
      WorkFacet.form => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final v in offeredForms(t, _f))
            option(
              id: 'form-${v.name}',
              label: _formLabel(context, v),
              count: t.forms[v] ?? 0,
              on: _f.forms.contains(v),
              onTap: () => _set(_f.toggleForm(v)),
              lead: switch (v) {
                WorkForm.audio => const Icon(Ti.headphones, size: 16),
                WorkForm.notesOnly => const Icon(Ti.quote, size: 16),
                _ => const Icon(Ti.book2, size: 16),
              },
            ),
        ],
      ),
      WorkFacet.kind => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final v in catalogueKinds)
            option(
              id: 'kind-${v.name}',
              label: workKindLabel(v),
              count: t.kinds[v] ?? 0,
              on: _f.kinds.contains(v),
              onTap: () => _set(_f.toggleKind(v)),
            ),
        ],
      ),
      WorkFacet.state => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final v in const [
            WorkState.active,
            WorkState.paused,
            WorkState.notStarted,
            WorkState.finished,
            WorkState.abandoned,
          ])
            option(
              id: 'state-${v.name}',
              label: _stateLabel(context, v, catalogue: catalogue),
              count: t.states[v] ?? 0,
              on: _f.states.contains(v),
              onTap: () => _set(_f.toggleState(v)),
              lead: _Dot(color: workStateColor(context, v)),
            ),
        ],
      ),
      WorkFacet.era => _eras(context, t),
      WorkFacet.rating => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          SegmentedButton<RatingScope>(
            key: const ValueKey('filter-rating-scope'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              for (final s in RatingScope.values)
                ButtonSegment(
                  value: s,
                  label: Text(
                    _scopeLabel(context, s),
                    key: ValueKey('filter-rating-scope-${s.name}'),
                  ),
                ),
            ],
            selected: {_f.ratingScope},
            onSelectionChanged: (s) => _set(_f.copyWith(ratingScope: s.single)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final v in WorkRatingFloor.values)
                option(
                  id: 'rating-${v.name}',
                  label: _ratingLabel(context, v),
                  count: t.ratings[v] ?? 0,
                  on: v == WorkRatingFloor.any
                      ? _f.rating == WorkRatingFloor.any
                      : _f.rating == v,
                  onTap: () => _set(
                    v == WorkRatingFloor.any
                        ? _f.copyWith(rating: WorkRatingFloor.any)
                        : _f.toggleRating(v),
                  ),
                ),
            ],
          ),
        ],
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        if (heading)
          Row(
            spacing: 8,
            children: [
              Icon(
                switch (facet) {
                  WorkFacet.form || WorkFacet.kind => Ti.fileText,
                  WorkFacet.state => Ti.clock,
                  WorkFacet.era => Ti.calendar,
                  WorkFacet.rating => Ti.star,
                },
                size: IconSizes.inline,
                color: theme.colorScheme.primary,
              ),
              Text(
                _facetTitle(context, facet, catalogue: catalogue).toUpperCase(),
                style: theme.textTheme.labelMedium?.copyWith(
                  letterSpacing: 1.1,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        body,
      ],
    );
  }

  /// Seven bars, one for each era, as tall as the works in it; press a bar to choose the era. "No year" is a chip
  /// beneath, shown only when a work has no year.
  Widget _eras(BuildContext context, WorkTally t) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bars = t.eraBands;
    final most = bars
        .map((e) => t.eras[e] ?? 0)
        .fold<int>(1, (a, b) => b > a ? b : a);
    final none = t.eras[EraBand.noYear] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 4,
          children: [
            for (final e in bars)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _f.eras.contains(e),
                  label: '${eraLabel(context, e)}, ${t.eras[e] ?? 0}',
                  child: InkWell(
                    key: ValueKey('filter-era-${e.key}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _set(_f.toggleEra(e)),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            Text(
                              '${t.eras[e] ?? 0}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: _f.eras.contains(e)
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                                fontWeight: _f.eras.contains(e)
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 2),
                            SizedBox(
                              height: 56,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: ((t.eras[e] ?? 0) / most).clamp(
                                    0.06,
                                    1.0,
                                  ),
                                  widthFactor: 1,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: _f.eras.contains(e)
                                          ? scheme.primary
                                          : scheme.outlineVariant,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(5),
                                        bottom: Radius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            _WholeWords(
                              eraLabel(context, e),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                height: 1.1,
                                color: _f.eras.contains(e)
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (none > 0 || _f.eras.contains(EraBand.noYear))
          FilterChip(
            key: const ValueKey('filter-era-none'),
            selected: _f.eras.contains(EraBand.noYear),
            showCheckmark: false,
            label: Text('${eraLabel(context, EraBand.noYear)}  $none'),
            onSelected: (_) => _set(_f.toggleEra(EraBand.noYear)),
          ),
      ],
    );
  }
}

/// The colour of a state beside its words: a ring for a work not started.
class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ring = Theme.of(context).colorScheme.outline;
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: color == null ? Border.all(color: ring, width: 2) : null,
      ),
    );
  }
}

/// A short label under a narrow bar, centred, drawn a little smaller where its longest word is wider than the bar:
/// seven bars across a phone at large text leave less room than "Medieval", and a word broken into "Medi / eval"
/// cannot be read.
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.text, {required this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
        final size = style?.fontSize ?? 10;
        final fit = widest > box.maxWidth && widest > 0
            ? size * box.maxWidth / widest * 0.98
            : size;
        return Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 3,
          style: style?.copyWith(fontSize: fit) ?? TextStyle(fontSize: fit),
        );
      },
    );
  }
}
