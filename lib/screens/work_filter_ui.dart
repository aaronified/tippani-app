import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/models.dart';
import '../library/work_filters.dart';
import '../library/work_rating.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'status_bar.dart';
import 'work_form_screen.dart' show workKindLabel;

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

String _eraLabel(BuildContext c, WorkEra e) => switch (e) {
  WorkEra.ancient => c.tr('app.filters.era_ancient'),
  WorkEra.medieval => c.tr('app.filters.era_medieval'),
  WorkEra.earlyModern => c.tr('app.filters.era_early_modern'),
  WorkEra.c1800s => c.tr('app.filters.era_1800s'),
  WorkEra.to1949 => c.tr('app.filters.era_to_1949'),
  WorkEra.late1900s => c.tr('app.filters.era_late_1900s'),
  WorkEra.since2000 => c.tr('app.filters.era_2000s'),
  WorkEra.noYear => c.tr('app.filters.era_no_year'),
};

String _eraRange(BuildContext c, WorkEra e) => switch (e) {
  WorkEra.ancient => c.tr('app.filters.era_ancient_range'),
  WorkEra.medieval => c.tr('app.filters.era_medieval_range'),
  WorkEra.earlyModern => c.tr('app.filters.era_early_modern_range'),
  WorkEra.c1800s => c.tr('app.filters.era_1800s_range'),
  WorkEra.to1949 => c.tr('app.filters.era_to_1949_range'),
  WorkEra.late1900s => c.tr('app.filters.era_late_1900s_range'),
  WorkEra.since2000 => c.tr('app.filters.era_2000s_range'),
  WorkEra.noYear => c.tr('app.filters.era_no_year'),
};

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
  WorkLens.ancientMedieval => c.tr('app.filters.lens_ancient_medieval'),
  WorkLens.watchingNow => c.tr('app.filters.lens_watching_now'),
  WorkLens.unwatched => c.tr('app.filters.lens_unwatched'),
  WorkLens.highlyRated => c.tr('app.filters.lens_highly_rated'),
};

String _lensNote(BuildContext c, WorkLens l) => switch (l) {
  WorkLens.readingNow => c.tr('app.filters.lens_reading_now_note'),
  WorkLens.audiobooks => c.tr('app.filters.lens_audiobooks_note'),
  WorkLens.notesOnly => c.tr('app.filters.lens_notes_only_note'),
  WorkLens.wellRatedUnread => c.tr('app.filters.lens_well_rated_unread_note'),
  WorkLens.ancientMedieval => c.tr('app.filters.lens_ancient_medieval_note'),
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
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final lens in WorkLens.of(catalogue: catalogue))
            Builder(
              builder: (context) {
                final on = filters == lens.filters;
                final fg = on ? scheme.onPrimary : scheme.onSurface;
                return Material(
                  color: on ? scheme.primary : scheme.surfaceContainerHighest,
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
      ),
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

  /// Opens the sheet, at [facet] when it is given.
  final void Function(WorkFacet? facet) onOpen;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          _DockButton(
            key: const ValueKey('works-filters'),
            icon: Ti.filter,
            label: context.tr('app.filters.dock_filters'),
            count: filters.choices,
            onTap: () => onOpen(null),
          ),
          for (final f in facetsOf(catalogue: catalogue))
            _DockButton(
              key: ValueKey('works-dock-${f.name}'),
              label: _facetTitle(context, f, catalogue: catalogue),
              count: _choicesIn(filters, f),
              onTap: () => onOpen(f),
            ),
        ],
      ),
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
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = count > 0;
    return Material(
      color: on ? scheme.secondaryContainer : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: on ? scheme.primary : scheme.outlineVariant),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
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
                    color: on ? scheme.onSecondaryContainer : scheme.onSurface,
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
    );
  }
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
  });

  final bool catalogue;
  final WorkFilters filters;
  final int shown, total;
  final ValueChanged<WorkFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip(String key, String label, WorkFilters without) => InputChip(
      key: ValueKey('works-chip-$key'),
      label: Text(label),
      visualDensity: VisualDensity.compact,
      onDeleted: () => onChanged(without),
      deleteIcon: const Icon(Ti.x, size: IconSizes.inline),
      deleteButtonTooltipMessage: context.tr('app.filters.remove_one'),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            filters.isEmpty && shown == total
                ? context.tr('identity.crumb.works.other', {'n': shown})
                : context.tr('app.works_view.n_of_total_works', {
                    'n': shown,
                    'total': total,
                  }),
            key: const ValueKey('works-count'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final v in filters.forms)
            chip(
              'form-${v.name}',
              _formLabel(context, v),
              filters.toggleForm(v),
            ),
          for (final v in filters.kinds)
            chip('kind-${v.name}', workKindLabel(v), filters.toggleKind(v)),
          for (final v in filters.states)
            chip(
              'state-${v.name}',
              _stateLabel(context, v, catalogue: catalogue),
              filters.toggleState(v),
            ),
          for (final v in filters.eras)
            chip('era-${v.name}', _eraLabel(context, v), filters.toggleEra(v)),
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
  });

  final List<Work> works;
  final WorkFormSets sets;
  final WorkFilters initial;
  final bool catalogue;
  final ValueChanged<WorkFilters> onChanged;
  final WorkFacet? focus;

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
    final facets = facetsOf(catalogue: catalogue);
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('app.filters.sheet_title'),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('filter-clear'),
                    onPressed: _f.isEmpty ? null : () => _set(WorkFilters.none),
                    child: Text(context.tr('app.filters.clear')),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 18,
                  children: [
                    for (final f in facets)
                      KeyedSubtree(
                        key: _keys[f],
                        child: _section(context, f, counts),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  key: const ValueKey('filter-show'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    trn('app.filters.show', counts.kept),
                    key: const ValueKey('filter-show-text'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, WorkFacet facet, WorkTally t) {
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
      spacing: 8,
      children: [
        Text(
          _facetTitle(context, facet, catalogue: catalogue).toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            letterSpacing: 1.1,
            color: theme.colorScheme.onSurfaceVariant,
          ),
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
    const bars = [
      WorkEra.ancient,
      WorkEra.medieval,
      WorkEra.earlyModern,
      WorkEra.c1800s,
      WorkEra.to1949,
      WorkEra.late1900s,
      WorkEra.since2000,
    ];
    final most = bars
        .map((e) => t.eras[e] ?? 0)
        .fold<int>(1, (a, b) => b > a ? b : a);
    final none = t.eras[WorkEra.noYear] ?? 0;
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
                  label:
                      '${_eraLabel(context, e)}, ${_eraRange(context, e)}, ${t.eras[e] ?? 0}',
                  child: InkWell(
                    key: ValueKey('filter-era-${e.name}'),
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
                            Text(
                              _eraLabel(context, e),
                              textAlign: TextAlign.center,
                              maxLines: 2,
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
        if (none > 0 || _f.eras.contains(WorkEra.noYear))
          FilterChip(
            key: const ValueKey('filter-era-noYear'),
            selected: _f.eras.contains(WorkEra.noYear),
            showCheckmark: false,
            label: Text('${_eraLabel(context, WorkEra.noYear)}  $none'),
            onSelected: (_) => _set(_f.toggleEra(WorkEra.noYear)),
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
