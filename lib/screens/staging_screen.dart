import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../text/human_date.dart';
import '../theme/danger.dart';

import '../api/server_call.dart';
import '../imports/import_service.dart';
import '../imports/trim_text.dart';
import '../library/models.dart';
import 'library_widgets.dart';
import 'quote_form_screen.dart' show quoteColour, quoteColourName;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import 'background_queue.dart';
import '../theme/icon_sizes.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/fitting_segments.dart';
import '../theme/elevation.dart';
import '../text/text_direction.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/colour_swatch.dart';
import '../widgets/large_text.dart';
import '../widgets/problem_note.dart';

String _kindWord(String kind) => switch (kind) {
  'book' => tx('unit.book.one'),
  'movie' => tx('unit.film.one'),
  'show' => tx('unit.show.one'),
  'game' => tx('unit.game.one'),
  _ => tx('unit.title.one'),
};

/// What importing from [source] is called.
String sourceName(String source) {
  final k = source.replaceAll('_', '-');
  for (final s in importSources) {
    if (s.kind == k ||
        s.kind == '$k-html' ||
        s.kind.replaceAll('-html', '') == k) {
      return s.title;
    }
  }
  return switch (source) {
    'kindle_clippings' => tx('import.source.kindle-clippings.title'),
    'readest_json' => 'Readest',
    'kindle_notebook' => tx('import.source.kindle-notebook.title'),
    'imdb' => tx('app.staging.imdb_quotes'),
    _ =>
      source.isEmpty ? tx('app.staging.import') : source.replaceAll('_', ' '),
  };
}

/// The server's queue of imported quotes, waiting for the reader to say yes: look them over, fix where each came
/// from, move a group onto the right book or film, then approve or discard. Nothing imported reaches the library
/// until it is approved here.
class StagingScreen extends StatefulWidget {
  const StagingScreen({
    super.key,
    required this.service,
    this.onApproved,
    this.onChanged,
  });

  final ImportService service;

  /// Called after quotes were added to the library on the server, so the phone can pull them.
  final Future<void> Function()? onApproved;

  /// Called after the queue changed (its size is the argument).
  final ValueChanged<int>? onChanged;

  @override
  State<StagingScreen> createState() => _StagingScreenState();
}

class _StagingScreenState extends State<StagingScreen> {
  static const _page = 300;

  Staging _staging = Staging.empty;
  final _quotes = <StagedQuote>[];
  bool _loading = true;
  String? _problem;
  int _batch = 0;
  final _picked = <int>{};

  /// 0 to 1 while an approval runs and says how far it has got, else null.
  double? _approving;

  /// What the reader has asked of the server, sent one at a time behind the screen; the list is read again,
  /// quietly, when it empties.
  late final BackgroundQueue _queue = BackgroundQueue(
    resync: () => _load(quiet: true),
  )..addListener(() => mounted ? setState(() {}) : null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _queue.dispose();
    super.dispose();
  }

  /// [quiet]: read the queue again behind the screen, keeping the list as it is until the answer lands (and keeping
  /// it if the answer does not come).
  Future<void> _load({bool more = false, bool quiet = false}) async {
    if (!more && !quiet) setState(() => _loading = true);
    try {
      final s = await widget.service.staged(
        batchId: _batch,
        limit: _page,
        offset: more ? _quotes.length : 0,
      );
      if (!mounted) return;
      setState(() {
        _staging = s;
        if (!more) _quotes.clear();
        _quotes.addAll(s.quotes);
        _picked.removeWhere((id) => !_quotes.any((q) => q.id == id));
        _loading = false;
        _problem = null;
      });
      widget.onChanged?.call(s.pending);
    } on ServerException catch (e) {
      if (!mounted) return;
      if (quiet && _staging != Staging.empty) {
        _say(e.message);
      } else {
        setState(() {
          _loading = false;
          _problem = e.message;
        });
      }
    }
  }

  void _say(String m) {
    final s = ScaffoldMessenger.of(context);
    s.clearSnackBars();
    s.showSnackBar(SnackBar(content: Text(m)));
  }

  /// Sends a change in the background, in the order it was asked for. Nothing waits for it: the rows it concerns are
  /// already gone from the list, and the list is read again when the queue is empty.
  void _enqueue(Future<void> Function() job) => _queue.add(() async {
    try {
      await job();
    } on ServerException catch (e) {
      if (mounted) _say(e.message);
    }
  });

  /// Takes what [sel] names out of the list now, before the server has answered; the read that follows puts right
  /// anything the server did not take.
  void _dropLocally(StagedSelector sel) {
    final inBatch = sel.batchId > 0
        ? {
            for (final w in _staging.works)
              if (w.batchId == sel.batchId) w.id,
          }
        : const <int>{};
    final gone = [
      for (final q in _quotes)
        if (sel.all ||
            sel.ids.contains(q.id) ||
            sel.workIds.contains(q.workId) ||
            inBatch.contains(q.workId))
          q.id,
    ];
    if (gone.isEmpty) return;
    setState(() {
      _quotes.removeWhere((q) => gone.contains(q.id));
      _picked.removeAll(gone);
      _staging = Staging(
        pending: (_staging.pending - gone.length).clamp(0, 1 << 30),
        total: _staging.total,
        batches: _staging.batches,
        works: _staging.works,
        quotes: _staging.quotes,
      );
    });
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return yes == true;
  }

  StagedSelector get _selection => _picked.isNotEmpty
      ? StagedSelector.quotes(_picked.toList())
      : _batch > 0
      ? StagedSelector.batch(_batch)
      : const StagedSelector.everything();

  /// Sends [sel] to the library in the background. The quotes leave the list at once; a thin bar at the top says how
  /// far the server has got, and the words say what came of it. The reader can carry on meanwhile.
  Future<void> _approve(StagedSelector sel) async {
    _dropLocally(sel);
    _enqueue(() async {
      if (mounted) setState(() => _approving = 0);
      ApprovalOutcome? out;
      String? error;
      try {
        out = await widget.service.approve(
          sel,
          onProgress: (d, t) {
            if (mounted && t > 0) setState(() => _approving = d / t);
          },
        );
      } on ServerException catch (e) {
        error = e.message;
      } finally {
        if (mounted) setState(() => _approving = null);
      }
      if (!mounted) return;
      if (error != null || out == null || !out.ok) {
        _say(
          error ??
              out?.message ??
              context.tr('app.staging.the_server_could_not_add_those'),
        );
        return;
      }
      final parts = [
        if (out.added > 0) tx('app.staging.n_added', {'n': out.added}),
        if (out.enriched > 0) tx('app.staging.n_enriched', {'n': out.enriched}),
        if (out.relinked > 0) tx('app.staging.n_matched', {'n': out.relinked}),
        if (out.skipped > 0) tx('app.staging.n_skipped', {'n': out.skipped}),
      ];
      _say(parts.isEmpty ? tx('app.staging.approved') : parts.join(' · '));
      await widget.onApproved?.call();
    });
  }

  Future<void> _discard(StagedSelector sel, int n) async {
    if (!await _confirm(
      trn('app.staging.discard_quotes', n),
      context.tr('staging.discard.confirm.body'),
      context.tr('common.unsaved.discard.label'),
    )) {
      return;
    }
    _dropLocally(sel);
    _enqueue(() async {
      final gone = await widget.service.discard(sel);
      if (mounted) _say(tx('app.staging.discarded_gone', {'gone': gone}));
    });
  }

  Future<void> _edit(
    StagedSelector sel,
    StagedEdit change,
    String said,
  ) async => _enqueue(() async {
    final n = await widget.service.edit(sel, change);
    if (mounted) _say(tx('app.staging.said_n', {'said': said, 'n': n}));
  });

  Future<void> _move(StagedSelector sel) async {
    final others = [
      for (final w in _staging.works)
        if (!_quotes
            .where((q) => _picked.contains(q.id))
            .any((q) => q.workId == w.id))
          w,
    ];
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _MoveSheet(service: widget.service, groups: others),
    );
    if (choice == null) return;
    setState(_picked.clear);
    _enqueue(() async {
      if (choice is WorkChoice) {
        await widget.service.move(sel, onto: choice);
      } else if (choice is StagedWork) {
        await widget.service.move(sel, mergeInto: choice.id);
      }
      if (mounted) _say(tx('app.staging.moved'));
    });
  }

  Future<void> _editQuote(StagedQuote q) async {
    final r = await showModalBottomSheet<_QuoteResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) =>
          _QuoteSheet(quote: q, canEditText: widget.service.canEditText),
    );
    if (r == null) return;
    final words = r.text;
    // The words go first and alone: a clash (409) or a refusal leaves the row as it was, and the fields are not sent
    // for a save that was refused. All of it goes in the background, in one piece.
    final sendWords = words != null && !words.isEmpty;
    final sendFields = words == null || r.edit.toJson().isNotEmpty;
    _enqueue(() async {
      if (sendWords) await widget.service.editText(q.id, words);
      if (sendFields) {
        final n = await widget.service.edit(
          StagedSelector.quotes([q.id]),
          r.edit,
        );
        if (mounted) _say(tx('app.staging.saved_n', {'n': n}));
      } else if (mounted) {
        _say(tx('app.staging.saved'));
      }
    });
  }

  Future<void> _bulkFields(StagedSelector sel, int n) async {
    final r = await showModalBottomSheet<StagedEdit>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _FieldsSheet(count: n),
    );
    if (r != null) await _edit(sel, r, tx('app.staging.edited'));
  }

  Future<void> _shift(StagedSelector sel, int n) async {
    final r = await showModalBottomSheet<StagedEdit>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ShiftSheet(count: n),
    );
    if (r != null) await _edit(sel, r, tx('app.staging.shifted'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pending = _staging.pending;
    final batches = _staging.batches;
    final groups = <StagedWork>[
      for (final w in _staging.works)
        if (_batch == 0 || w.batchId == _batch) w,
    ];
    final byWork = <int, List<StagedQuote>>{};
    for (final q in _quotes) {
      (byWork[q.workId] ??= []).add(q);
    }
    final hasSelection = _picked.isNotEmpty;
    final shown = _quotes.length;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('shell.drawer.pending.label')),
        actions: [
          if (pending > 0)
            PopupMenuButton<String>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('settings.appearance.contrast.more.label'),
              onSelected: (v) async {
                if (v == 'approve') {
                  await _approve(
                    _batch > 0
                        ? StagedSelector.batch(_batch)
                        : const StagedSelector.everything(),
                  );
                } else if (v == 'discard') {
                  await _discard(
                    _batch > 0
                        ? StagedSelector.batch(_batch)
                        : const StagedSelector.everything(),
                    _batch > 0
                        ? batches.firstWhere((b) => b.id == _batch).quotes
                        : pending,
                  );
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'approve',
                  child: Text(
                    _batch > 0
                        ? context.tr('app.staging.approve_this_file')
                        : tx('app.staging.approve_all_pending', {
                            'pending': pending,
                          }),
                  ),
                ),
                PopupMenuItem(
                  value: 'discard',
                  child: Text(
                    _batch > 0
                        ? context.tr('app.staging.discard_this_file')
                        : context.tr('staging.discard-all.label'),
                  ),
                ),
              ],
            ),
        ],
        bottom: _queue.working
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _approving),
              )
            : null,
      ),
      body: UnderTheBar(
        builder: (context) => _problem != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_problem!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _load,
                        child: Text(context.tr('common.source.retry')),
                      ),
                    ],
                  ),
                ),
              )
            : _loading
            ? const Center(child: CircularProgressIndicator())
            : pending == 0 && groups.isEmpty
            ? EmptyState(
                icon: Ti.inbox,
                title: context.tr('app.staging.nothing_waiting'),
                hint: context.tr('app.staging.an_import_lands_here_first_and'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  EdgeInsets.fromLTRB(16, 8, 16, 32),
                ),
                children: [
                  if (batches.length > 1)
                    SizedBox(
                      height: 48,
                      child: EdgeFade(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  context.tr('app.staging.all_files_pending', {
                                    'pending': pending,
                                  }),
                                ),
                                selected: _batch == 0,
                                onSelected: (_) {
                                  _batch = 0;
                                  _picked.clear();
                                  _load();
                                },
                              ),
                            ),
                            for (final b in batches)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(
                                    context.tr('app.staging.filename_quotes', {
                                      'filename': b.filename.isEmpty
                                          ? sourceName(b.source)
                                          : b.filename,
                                      'quotes': b.quotes,
                                    }),
                                  ),
                                  selected: _batch == b.id,
                                  onSelected: (_) {
                                    _batch = b.id;
                                    _picked.clear();
                                    _load();
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      trn('app.staging.quotes_waiting', pending),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final w in groups)
                    _GroupCard(
                      work: w,
                      quotes: byWork[w.id] ?? const [],
                      picked: _picked,
                      onToggle: (id) => setState(
                        () => _picked.contains(id)
                            ? _picked.remove(id)
                            : _picked.add(id),
                      ),
                      onToggleGroup: (on) => setState(() {
                        final ids = (byWork[w.id] ?? const []).map((q) => q.id);
                        on ? _picked.addAll(ids) : _picked.removeAll(ids);
                      }),
                      onTapQuote: _editQuote,
                      onApprove: () => _approve(StagedSelector.works([w.id])),
                      onDiscard: () =>
                          _discard(StagedSelector.works([w.id]), w.quotes),
                      onMove: () {
                        _picked
                          ..clear()
                          ..addAll((byWork[w.id] ?? const []).map((q) => q.id));
                        _move(StagedSelector.works([w.id]));
                      },
                    ),
                  if (shown < _staging.total)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton(
                        onPressed: () => _load(more: true),
                        child: Text(
                          context.tr('app.staging.show_more_shown_of_total', {
                            'shown': shown,
                            'total': _staging.total,
                          }),
                        ),
                      ),
                    ),
                ],
              ),
      ),
      // Approving is what the screen is for, so with nothing ticked the whole queue's (or the chosen file's) approve
      // stands in front rather than only behind the menu; ticking rows swaps it for the selection's own bar (F-032).
      // Both are bars under the list, never over it, so no quote is read round a button (ADR-0133).
      bottomNavigationBar: hasSelection
          ? _SelectionBar(
              count: _picked.length,
              onClear: () => setState(_picked.clear),
              onApprove: () => _approve(_selection),
              onDiscard: () => _discard(_selection, _picked.length),
              onColour: (c) => _edit(
                _selection,
                StagedEdit(color: c),
                context.tr('app.staging.colour_changed'),
              ),
              onFavourite: (on) => _edit(
                _selection,
                StagedEdit(favorite: on),
                on
                    ? context.tr('quiz.card.favourite.on.label')
                    : context.tr('app.staging.unfavourited'),
              ),
              onFields: () => _bulkFields(_selection, _picked.length),
              onShift: () => _shift(_selection, _picked.length),
              onMove: () => _move(_selection),
            )
          : pending > 0
          ? _ApproveBar(
              words: _batch > 0
                  ? context.tr('app.staging.approve_this_file')
                  : tx('app.staging.approve_all_pending', {'pending': pending}),
              onPressed: () => _approve(
                _batch > 0
                    ? StagedSelector.batch(_batch)
                    : const StagedSelector.everything(),
              ),
            )
          : null,
    );
  }
}

/// The bar a choice about the queue stands in, under the list: the selection's, or approving everything.
class _QueueBar extends StatelessWidget {
  const _QueueBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    elevation: Elevation.of(context, Lift.floating),
    shadowColor: Elevation.shadowOf(context),
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: child,
      ),
    ),
  );
}

/// With nothing ticked: how to approve only some, and the press that approves all of them.
class _ApproveBar extends StatelessWidget {
  const _ApproveBar({required this.words, required this.onPressed});

  final String words;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _QueueBar(
    child: SizedBox(
      width: double.infinity,
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 8,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              context.tr('app.staging.tick_for_some'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          OutlinedButton.icon(
            key: const ValueKey('staging-approve-all'),
            icon: const Icon(Ti.check),
            label: Text(words),
            onPressed: onPressed,
          ),
        ],
      ),
    ),
  );
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.work,
    required this.quotes,
    required this.picked,
    required this.onToggle,
    required this.onToggleGroup,
    required this.onTapQuote,
    required this.onApprove,
    required this.onDiscard,
    required this.onMove,
  });

  final StagedWork work;
  final List<StagedQuote> quotes;
  final Set<int> picked;
  final ValueChanged<int> onToggle;
  final ValueChanged<bool> onToggleGroup;
  final ValueChanged<StagedQuote> onTapQuote;
  final VoidCallback onApprove, onDiscard, onMove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final standalone = work.standalone || work.title.isEmpty;
    final allPicked =
        quotes.isNotEmpty && quotes.every((q) => picked.contains(q.id));
    final destination = standalone
        ? context.tr('app.staging.will_be_saved_as_quotes_of')
        : work.targetId > 0
        ? tx('app.staging.joins_your_target_titlex', {
            'target_title': work.targetTitle,
            'x': work.targetYear != 0 ? ' (${yearText(work.targetYear)})' : '',
          })
        : tx('app.staging.will_be_added_as_a_new', {'x': _kindWord(work.kind)});
    final who = [
      if (work.author.isNotEmpty) work.author,
      if (work.year != 0) yearText(work.year),
    ].join(' · ');
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: allPicked,
                  onChanged: quotes.isEmpty
                      ? null
                      : (v) => onToggleGroup(v ?? false),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LibraryText(
                          standalone
                              ? context.tr('app.staging.quotes_of_their_own')
                              : work.title,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (who.isNotEmpty)
                          LibraryText(
                            who,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          destination,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                        if (work.ambiguous)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              context.tr(
                                'app.staging.you_have_more_than_one_title',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          ),
                        if (work.pinned)
                          Text(
                            context.tr(
                              'app.staging.you_chose_this_destination',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Ti.dotsVertical),
                  tooltip: context.tr('app.staging.this_group'),
                  onSelected: (v) => switch (v) {
                    'approve' => onApprove(),
                    'discard' => onDiscard(),
                    _ => onMove(),
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'approve',
                      child: Text(context.tr('app.staging.approve_this_group')),
                    ),
                    PopupMenuItem(
                      value: 'move',
                      child: Text(
                        context.tr('app.staging.move_to_another_work'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'discard',
                      child: Text(context.tr('app.staging.discard_this_group')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (quotes.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                standalone
                    ? context.tr('app.staging.no_quotes_left_in_this_group')
                    : tx('app.staging.no_quotes_approving_adds_the_x', {
                        'x': _kindWord(work.kind),
                      }),
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (final q in quotes)
            _QuoteRow(
              quote: q,
              selected: picked.contains(q.id),
              onToggle: () => onToggle(q.id),
              onTap: () => onTapQuote(q),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({
    required this.quote,
    required this.selected,
    required this.onToggle,
    required this.onTap,
  });

  final StagedQuote quote;
  final bool selected;
  final VoidCallback onToggle, onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final where = [
      if (quote.chapter.isNotEmpty) quote.chapter,
      if (quote.location.isNotEmpty) quote.location,
      if (quote.timestamp.isNotEmpty) quote.timestamp,
      if (quote.character.isNotEmpty) quote.character,
    ].join(' · ');
    // the colour bar stands on the side the words start at, as on a shelf's card
    final rtl = textDirectionOf(quote.text) == TextDirection.rtl;
    final bar = BorderSide(color: quoteColour(quote.color), width: 4);
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: rtl ? BorderSide.none : bar,
            right: rtl ? bar : BorderSide.none,
          ),
          color: selected
              ? scheme.secondaryContainer.withValues(alpha: 0.5)
              : null,
        ),
        padding: EdgeInsets.fromLTRB(rtl ? 4 : 0, 4, rtl ? 8 : 12, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // as wide as the group's own box, so the two ticks and the two columns of words line up
            SizedBox(
              width: 48,
              child: Checkbox(
                value: selected,
                onChanged: (_) => onToggle(),
                visualDensity: VisualDensity.compact,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LibraryText(
                      quote.text,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (quote.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          context.tr('app.staging.note_note', {
                            'note': quote.note,
                          }),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (quote.translation.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: LibraryText(
                          quote.translation,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    if (where.isNotEmpty || quote.tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          [
                            if (where.isNotEmpty) where,
                            if (quote.tags.isNotEmpty)
                              quote.tags.map((t) => '#$t').join(' '),
                          ].join('   '),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (quote.favorite)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Icon(
                  Ti.heartFilled,
                  size: IconSizes.inline,
                  color: scheme.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onClear,
    required this.onApprove,
    required this.onDiscard,
    required this.onColour,
    required this.onFavourite,
    required this.onFields,
    required this.onShift,
    required this.onMove,
  });

  final int count;
  final VoidCallback onClear, onApprove, onDiscard, onFields, onShift, onMove;
  final ValueChanged<String> onColour;
  final ValueChanged<bool> onFavourite;

  @override
  Widget build(BuildContext context) {
    return _QueueBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: context.tr('common.selection.clear.aria'),
                icon: const Icon(Ti.x),
                onPressed: onClear,
              ),
              Expanded(
                // the answers go under the count where one line cannot hold both, so no word is squeezed (ADR-0147)
                child: OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr('app.staging.count_selected', {
                        'count': count,
                      }),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: onDiscard,
                          child: Text(
                            context.tr('common.unsaved.discard.label'),
                          ),
                        ),
                        FilledButton(
                          onPressed: onApprove,
                          child: Text(
                            context.tr('app.staging.approve_count', {
                              'count': count,
                            }),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          EdgeFade(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in quoteColors)
                    IconButton(
                      tooltip: context.tr('app.staging.make_it_c', {'c': c}),
                      icon: CircleAvatar(
                        radius: 9,
                        backgroundColor: quoteColour(c),
                      ),
                      onPressed: () => onColour(c),
                    ),
                  IconButton(
                    tooltip: context.tr('common.field.favourite.label'),
                    icon: const Icon(Ti.heart),
                    onPressed: () => onFavourite(true),
                  ),
                  IconButton(
                    tooltip: context.tr('staging.bulk.unfavourite.tip'),
                    icon: const Icon(Ti.heartBroken),
                    onPressed: () => onFavourite(false),
                  ),
                  TextButton.icon(
                    onPressed: onFields,
                    icon: const Icon(Ti.pencil),
                    label: Text(context.tr('app.staging.edit_fields')),
                  ),
                  TextButton.icon(
                    onPressed: onShift,
                    icon: const Icon(Ti.arrowsUpDown),
                    label: Text(context.tr('app.staging.locations')),
                  ),
                  TextButton.icon(
                    onPressed: onMove,
                    icon: const Icon(Ti.folderShare),
                    label: Text(context.tr('staging.bulk.move.label')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sheet's frame: its name, the fields scrolling under it, and, where it has one, the press that does the thing
/// held at the foot beside Cancel, so neither is at the end of a long form (ADR-0133). Rides above the keyboard.
Widget _sheet(
  BuildContext context,
  String title,
  List<Widget> children, {
  Widget? action,
}) => Padding(
  padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      Flexible(
        child: VerticalEdgeFade(
          child: SingleChildScrollView(
            // a field's floating label stands above its box, and the scroll view would cut the first one's off
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
      if (action != null)
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.tr('common.action.cancel.label')),
                ),
                action,
              ],
            ),
          ),
        ),
    ],
  ),
);

/// What the quote sheet hands back: the fields of the bulk door, and the words when they were changed.
class _QuoteResult {
  const _QuoteResult(this.edit, this.text);
  final StagedEdit edit;
  final StagedTextEdit? text;
}

/// Edits one staged quote: its colour, favourite mark and where it came from, and, on a server that allows it, its
/// words. Without that, the words are shown and the sheet says why they cannot be changed here.
class _QuoteSheet extends StatefulWidget {
  const _QuoteSheet({required this.quote, required this.canEditText});
  final StagedQuote quote;
  final bool canEditText;

  @override
  State<_QuoteSheet> createState() => _QuoteSheetState();
}

class _QuoteSheetState extends State<_QuoteSheet> {
  late String _color = widget.quote.color;
  late bool _fav = widget.quote.favorite;
  late final _chapter = TextEditingController(text: widget.quote.chapter);
  late final _location = TextEditingController(text: widget.quote.location);
  late final _character = TextEditingController(text: widget.quote.character);
  late final _actor = TextEditingController(text: widget.quote.actor);
  late final _timestamp = TextEditingController(text: widget.quote.timestamp);
  late final _words = TextEditingController(text: widget.quote.text);
  late final _note = TextEditingController(text: widget.quote.note);
  late final _translation = TextEditingController(
    text: widget.quote.translation,
  );
  String? _problem;
  final _problemKey = GlobalKey();

  @override
  void dispose() {
    for (final c in [
      _chapter,
      _location,
      _character,
      _actor,
      _timestamp,
      _words,
      _note,
      _translation,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _trim() async {
    final kept = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _TrimSheet(sentences: sentencesOf(_words.text)),
    );
    if (kept != null) setState(() => _words.text = kept);
  }

  void _save() {
    final q = widget.quote;
    String? ch(String old, TextEditingController c) =>
        c.text.trim() == old ? null : c.text.trim();
    StagedTextEdit? text;
    if (widget.canEditText) {
      final changed = StagedTextEdit(
        quote: ch(q.text, _words),
        note: ch(q.note, _note),
        translation: ch(q.translation, _translation),
      );
      if (!changed.isEmpty) {
        final quote = changed.quote ?? q.text;
        final note = changed.note ?? q.note;
        if (quote.isEmpty && note.isEmpty) {
          setState(
            () => _problem = context.tr('app.staging.a_quote_needs_words'),
          );
          // Save is pinned under a long form: the reason is brought into view, not left above or below it
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final at = _problemKey.currentContext;
            if (at != null) Scrollable.ensureVisible(at, alignment: 0.5);
          });
          return;
        }
        text = changed;
      }
    }
    Navigator.of(context).pop(
      _QuoteResult(
        StagedEdit(
          color: _color == q.color ? null : _color,
          favorite: _fav == q.favorite ? null : _fav,
          chapter: ch(q.chapter, _chapter),
          location: ch(q.location, _location),
          character: ch(q.character, _character),
          actor: ch(q.actor, _actor),
          timestamp: ch(q.timestamp, _timestamp),
        ),
        text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quote;
    final theme = Theme.of(context);
    Widget field(String label, TextEditingController c, String hint) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        textCapitalization: TextCapitalization.words,
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
    );
    Widget words(String label, TextEditingController c, {int min = 1}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            minLines: min,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _problem = null),
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
          ),
        );
    return _sheet(
      context,
      context.tr('app.staging.edit_imported'),
      [
        if (widget.canEditText) ...[
          words(context.tr('common.field.quote.label'), _words, min: 3),
          if (sentencesOf(_words.text).length > 1)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _trim,
                icon: const Icon(Ti.textDecrease),
                label: Text(context.tr('app.staging.trim_to_sentences')),
              ),
            ),
          words(context.tr('common.field.note.label'), _note),
          words(context.tr('common.field.translation.label'), _translation),
          if (_problem != null)
            Padding(
              key: _problemKey,
              padding: const EdgeInsets.only(bottom: 12),
              child: ProblemNote(message: _problem!),
            ),
        ] else ...[
          Text(
            context.tr('staging.form.quoted', {'text': q.text}),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('app.staging.words_need_a_newer_server'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 12),
        Text(
          context.tr('app.staging.a_staged_quote_keeps_both_kinds'),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          children: [
            for (final c in quoteColors)
              ColourSwatch(
                colour: quoteColour(c),
                label: quoteColourName(c),
                selected: _color == c,
                onTap: () => setState(() => _color = c),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('common.field.favourite.label')),
          value: _fav,
          onChanged: (v) => setState(() => _fav = v),
        ),
        field(context.tr('board.sort.chapter.label'), _chapter, 'optional'),
        field(context.tr('common.field.location.label'), _location, 'p.142'),
        field(
          context.tr('common.field.speaker.label'),
          _character,
          context.tr('staging.form.character.placeholder'),
        ),
        field(
          context.tr('common.field.actor.label'),
          _actor,
          context.tr('staging.form.actor.placeholder'),
        ),
        field(
          context.tr('common.field.timestamp.label'),
          _timestamp,
          '01:02:03',
        ),
      ],
      action: FilledButton(
        onPressed: _save,
        child: Text(context.tr('common.action.save.label')),
      ),
    );
  }
}

/// Picks a run of sentences to keep. Tapping one starts a new run at it; tapping another extends the run to reach it;
/// tapping inside the run starts again. Everything starts kept, so opening the sheet and pressing the button changes
/// nothing.
class _TrimSheet extends StatefulWidget {
  const _TrimSheet({required this.sentences});
  final List<String> sentences;

  @override
  State<_TrimSheet> createState() => _TrimSheetState();
}

class _TrimSheetState extends State<_TrimSheet> {
  late int _from = 0;
  late int _to = widget.sentences.length - 1;
  bool _all = true;

  void _tap(int i) => setState(() {
    if (_all) {
      _from = _to = i;
      _all = false;
    } else if (i < _from) {
      _from = i;
    } else if (i > _to) {
      _to = i;
    } else {
      _from = _to = i;
    }
  });

  @override
  Widget build(BuildContext context) {
    final s = widget.sentences;
    final scheme = Theme.of(context).colorScheme;
    return _sheet(
      context,
      context.tr('app.staging.trim_title'),
      [
        Text(
          tx('app.staging.trim_from_to', {
            'from': _from + 1,
            'to': _to + 1,
            'total': s.length,
          }),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < s.length; i++)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            selected: i >= _from && i <= _to,
            selectedTileColor: scheme.secondaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            title: Text(s[i]),
            onTap: () => _tap(i),
          ),
      ],
      action: FilledButton(
        onPressed: () =>
            Navigator.of(context).pop(keepSentences(s, _from, _to)),
        child: Text(context.tr('app.staging.use_these_sentences')),
      ),
    );
  }
}

/// The label of each box in the sheet that edits the picked quotes.
const _fieldLabels = {
  'chapter': 'app.quote_form.chapter',
  'location': 'common.field.location.label',
  'character': 'common.field.speaker.label',
  'actor': 'common.field.actor.label',
  'timestamp': 'common.field.timestamp.label',
};

/// Sets fields and tags on every selected quote. A field left alone is not touched; a field emptied is cleared.
class _FieldsSheet extends StatefulWidget {
  const _FieldsSheet({required this.count});
  final int count;

  @override
  State<_FieldsSheet> createState() => _FieldsSheetState();
}

class _FieldsSheetState extends State<_FieldsSheet> {
  final _touched = <String>{};
  final _c = {
    for (final k in ['chapter', 'location', 'character', 'actor', 'timestamp'])
      k: TextEditingController(),
  };
  final _add = TextEditingController();
  final _remove = TextEditingController();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _add.dispose();
    _remove.dispose();
    super.dispose();
  }

  List<String> _tags(TextEditingController c) => [
    for (final t in c.text.split(','))
      if (t.trim().isNotEmpty) t.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    String? v(String k) => _touched.contains(k) ? _c[k]!.text.trim() : null;
    return _sheet(
      context,
      tx('app.staging.edit_count_selected', {'count': widget.count}),
      [
        Text(
          context.tr('app.staging.only_the_boxes_you_type_in'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (final e in _c.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              textCapitalization: TextCapitalization.none,
              controller: e.value,
              onChanged: (_) => _touched.add(e.key),
              decoration: InputDecoration(
                labelText: context.tr(_fieldLabels[e.key]!),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            textCapitalization: TextCapitalization.none,
            controller: _add,
            decoration: InputDecoration(
              labelText: context.tr('common.action.add-tags.label'),
              helperText: context.tr('app.staging.separate_with_commas'),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            textCapitalization: TextCapitalization.none,
            controller: _remove,
            decoration: InputDecoration(
              labelText: context.tr('staging.fields.remove-tags.label'),
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ],
      action: FilledButton(
        onPressed: () => Navigator.of(context).pop(
          StagedEdit(
            chapter: v('chapter'),
            location: v('location'),
            character: v('character'),
            actor: v('actor'),
            timestamp: v('timestamp'),
            addTags: _tags(_add),
            removeTags: _tags(_remove),
          ),
        ),
        child: Text(
          context.tr('app.staging.apply_to_count', {'count': widget.count}),
        ),
      ),
    );
  }
}

/// Shifts the page numbers or timestamps of the selected quotes, for a file whose locations are off by a fixed
/// amount.
class _ShiftSheet extends StatefulWidget {
  const _ShiftSheet({required this.count});
  final int count;

  @override
  State<_ShiftSheet> createState() => _ShiftSheetState();
}

class _ShiftSheetState extends State<_ShiftSheet> {
  String _field = 'location';
  String _op = 'subtract';
  final _by = TextEditingController();

  @override
  void dispose() {
    _by.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needsNumber = const {
      'add',
      'subtract',
      'multiply',
      'divide',
    }.contains(_op);
    final number = double.tryParse(_by.text.trim());
    final ready =
        _op == 'reset' ||
        (needsNumber ? number != null : _by.text.trim().isNotEmpty);
    return _sheet(
      context,
      tx('app.staging.shift_locations_on_count_selected', {
        'count': widget.count,
      }),
      [
        FittingSegments<String>(
          tick: true,
          values: const ['location', 'timestamp'],
          label: (v) => context.tr(
            v == 'location'
                ? 'app.staging.page_location'
                : 'common.field.timestamp.label',
          ),
          selected: _field,
          onChanged: (v) => setState(() => _field = v),
        ),
        const SizedBox(height: 12),
        ChipWrap(
          children: [
            for (final o in const [
              'add',
              'subtract',
              'multiply',
              'divide',
              'set',
              'reset',
            ])
              ChoiceChip(
                label: Text(switch (o) {
                  'set' => context.tr('app.staging.set_to'),
                  _ => o,
                }),
                selected: _op == o,
                onSelected: (_) => setState(() => _op = o),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_op != 'reset')
          TextField(
            textCapitalization: TextCapitalization.none,
            controller: _by,
            onChanged: (_) => setState(() {}),
            keyboardType: needsNumber
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text,
            decoration: InputDecoration(
              labelText: needsNumber ? 'By' : 'To',
              hintText: needsNumber ? '5' : 'p.1',
              border: const OutlineInputBorder(),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          context.tr('app.staging.only_the_numbers_in_the_text'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      action: FilledButton(
        onPressed: !ready
            ? null
            : () => Navigator.of(context).pop(
                StagedEdit(
                  shiftField: _field,
                  shiftOp: _op,
                  shiftValue: needsNumber ? number : null,
                  shiftText: _op == 'set' ? _by.text.trim() : null,
                ),
              ),
        child: Text(context.tr('common.action.apply.label')),
      ),
    );
  }
}

/// Picks where staged quotes should go: a book or film already in the library, or another group in the queue.
class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.service, required this.groups});
  final ImportService service;
  final List<StagedWork> groups;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  List<WorkChoice>? _all;
  String? _problem;
  String _q = '';

  @override
  void initState() {
    super.initState();
    widget.service.destinations().then(
      (v) {
        if (mounted) setState(() => _all = v);
      },
      onError: (Object e) {
        if (mounted) {
          setState(
            () => _problem = e is ServerException
                ? e.message
                : context.tr('app.staging.could_not_read_your_library'),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final needle = _q.trim().toLowerCase();
    final shown = all == null
        ? const <WorkChoice>[]
        : [
            for (final w in all)
              if (needle.isEmpty ||
                  w.title.toLowerCase().contains(needle) ||
                  w.creator.toLowerCase().contains(needle))
                w,
          ];
    return _sheet(context, context.tr('staging.bulk.move.label'), [
      TextField(
        textCapitalization: TextCapitalization.none,
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
          prefixIcon: Icon(Ti.search),
          hintText: context.tr('app.staging.find_a_book_or_film_in'),
          hintMaxLines: hintLines(context),
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      if (_problem != null) Text(_problem!),
      if (all == null && _problem == null)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      // Every work that matches, in a list of its own built as it scrolls: a shelf of ten thousand is all there, not
      // the first sixty. It takes up to half the screen; typing narrows it.
      if (shown.isNotEmpty)
        SizedBox(
          height: math.min(
            shown.length * 72.0,
            MediaQuery.sizeOf(context).height / 2,
          ),
          child: ListView.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) {
              final w = shown[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(w.kind == 'book' ? Ti.book2 : Ti.movie),
                title: Text(w.title),
                subtitle: Text(
                  [
                    if (w.creator.isNotEmpty) w.creator,
                    if (w.year != 0) yearText(w.year),
                  ].join(' · '),
                ),
                onTap: () => Navigator.of(context).pop(w),
              );
            },
          ),
        ),
      if (widget.groups.isNotEmpty) ...[
        const Divider(),
        Text(
          context.tr('staging.move.merge.label'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        for (final g in widget.groups)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Ti.arrowsJoin),
            title: Text(
              g.title.isEmpty
                  ? context.tr('app.staging.quotes_of_their_own')
                  : g.title,
            ),
            subtitle: Text(countWords('quote', g.quotes)),
            onTap: () => Navigator.of(context).pop(g),
          ),
      ],
    ]);
  }
}
