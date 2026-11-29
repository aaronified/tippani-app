import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../tools/work_details_source.dart';
import '../tools/work_edit_service.dart';
import '../theme/tabler.dart';

/// The word the server uses for "in progress" on a work: reading a book, watching a film or show, playing a game.
String activeStatusOf(WorkKind kind) => switch (kind) {
  WorkKind.book || WorkKind.other => 'reading',
  WorkKind.game => 'playing',
  _ => 'watching',
};

/// What a shelf status is called, in the reader's language.
String shelfStatusLabel(BuildContext context, String status) =>
    switch (status) {
      'reading' => context.tr('common.shelf.reading.book.label'),
      'watching' => context.tr('common.shelf.reading.film.label'),
      'playing' => context.tr('common.shelf.playing.book.label'),
      'paused' => context.tr('common.shelf.paused.book.label'),
      'abandoned' => context.tr('common.shelf.abandoned.book.label'),
      'completed' => context.tr('common.field.finished.label'),
      _ => context.tr('app.shelf.not_started'),
    };

/// Where the reader is with a work: not started, in progress, paused, abandoned or finished, how far along, and
/// every time it was finished. The server owns the shelf (the same one the web shows), so a change goes there
/// first and the phone keeps the answer; offline, or for a work the server does not have, it is read-only.
class ShelfCard extends StatefulWidget {
  const ShelfCard({
    super.key,
    required this.work,
    required this.store,
    required this.onChanged,
  });

  final Work work;
  final LibraryStore store;

  /// Called after the phone has kept a new status, so the page can read it again.
  final VoidCallback onChanged;

  @override
  State<ShelfCard> createState() => _ShelfCardState();
}

class _ShelfCardState extends State<ShelfCard> {
  bool _busy = false;
  double? _dragging;

  /// What the server last answered, so the sheet shows a change at once, before the page has read it again.
  WorkDetails? _fresh;
  WorkDetails get _d => _fresh ?? widget.work.details;

  Future<void> _set(String status, {int progress = 0}) async {
    final source = DetailsScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (source == null || _busy) return;
    setState(() => _busy = true);
    try {
      final d = await source.setStatus(widget.work, status, progress: progress);
      if (d != null) {
        _fresh = d;
        await widget.store.setWorkDetails(widget.work.id, d);
        widget.onChanged();
      }
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _dragging = null;
        });
      }
    }
  }

  String _label(String status) => shelfStatusLabel(context, status);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final w = widget.work;
    final source = DetailsScope.of(context);
    final canSet = source != null && w.serverId != null;
    final active = activeStatusOf(w.kind);
    final status = _d.status;
    final inProgress = status == active || status == 'paused';
    final options = [active, 'paused', 'abandoned', 'completed'];
    final reads = [for (final r in _d.reads) r];
    final times = _d.timesFinished;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Ti.bookmark, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status.isEmpty
                      ? context.tr('common.action.shelf.label')
                      : '${context.tr('common.action.shelf.label')} · ${_label(status)}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (status.isNotEmpty && canSet)
                TextButton(
                  onPressed: _busy ? null : () => _set(''),
                  child: Text(context.tr('common.selection.shelf.clear.label')),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final o in options)
                ChoiceChip(
                  key: ValueKey('shelf-$o'),
                  label: Text(_label(o)),
                  selected: status == o,
                  onSelected: canSet && !_busy
                      ? (_) => _set(
                          o,
                          progress: o == 'completed' ? 100 : _d.progress,
                        )
                      : null,
                ),
            ],
          ),
          if (inProgress) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: (_dragging ?? _d.progress).toDouble(),
                    max: 100,
                    divisions: 20,
                    label: context.tr('app.shelf.round', {
                      'round': (_dragging ?? _d.progress).round(),
                    }),
                    onChanged: canSet && !_busy
                        ? (v) => setState(() => _dragging = v)
                        : null,
                    onChangeEnd: canSet && !_busy
                        ? (v) => _set(status, progress: v.round())
                        : null,
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    context.tr('app.shelf.round', {
                      'round': (_dragging ?? _d.progress).round(),
                    }),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ],
            ),
          ],
          if (!canSet)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr('app.shelf.the_shelf_is_kept_on_your'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (times > 0) ...[
            const SizedBox(height: 8),
            Text(
              times == 1
                  ? context.tr('app.shelf.finished_once')
                  : context.tr('app.shelf.finished_n_times', {'n': times}),
              style: theme.textTheme.labelLarge,
            ),
          ],
          _ReadsEditor(
            work: w,
            reads: reads,
            fresh: (d) {
              _fresh = d;
              widget.onChanged();
              if (mounted) setState(() {});
            },
            store: widget.store,
          ),
        ],
      ),
    );
  }
}

/// The shelf status as one button: it says where the reader is with the work ("Reading · 40%") and opens a sheet
/// with the choices, the progress bar and the times it was finished.
class ShelfButton extends StatelessWidget {
  const ShelfButton({
    super.key,
    required this.work,
    required this.store,
    required this.onChanged,
  });

  final Work work;
  final LibraryStore store;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final d = work.details;
    final label = d.status.isEmpty
        ? context.tr('common.action.shelf.label')
        : d.progress > 0 && d.status != 'completed'
        ? '${shelfStatusLabel(context, d.status)} · ${d.progress}%'
        : shelfStatusLabel(context, d.status);
    final source = DetailsScope.of(context);
    final edit = WorkEditScope.of(context);
    return FilledButton.tonalIcon(
      key: const ValueKey('shelf-button'),
      icon: const Icon(Ti.bookmark),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => DetailsScope(
          source: source,
          child: WorkEditScope(
            service: edit,
            child: SafeArea(
              child: SingleChildScrollView(
                child: ShelfCard(
                  work: work,
                  store: store,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _shown(String date) => date.isEmpty ? '—' : date;

/// The past reads of a work, each one changeable: its dates (a tap opens the date picker), how it ended, and a
/// button to take it out; and "Add a read" for one that was never logged. The read in progress is the shelf
/// status's, so it is listed and not editable. Written through to the server, which keeps the log; with no server
/// the reads are only shown.
class _ReadsEditor extends StatefulWidget {
  const _ReadsEditor({
    required this.work,
    required this.reads,
    required this.fresh,
    required this.store,
  });

  final Work work;
  final List<ReadEntry> reads;
  final LibraryStore store;

  /// Told the work's record as the server now holds it, after a change.
  final ValueChanged<WorkDetails> fresh;

  @override
  State<_ReadsEditor> createState() => _ReadsEditorState();
}

class _ReadsEditorState extends State<_ReadsEditor> {
  bool _busy = false;

  Future<void> _do(Future<void> Function(WorkEditService svc) change) async {
    final svc = WorkEditScope.of(context);
    final source = DetailsScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (svc == null || source == null || _busy) return;
    setState(() => _busy = true);
    try {
      await change(svc);
      final d = await source.fetch(widget.work);
      if (d != null) {
        await widget.store.setWorkDetails(widget.work.id, d);
        widget.fresh(d);
      }
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static DateTime? _parse(String s) {
    final m = RegExp(r'^(\d{4})(?:-(\d{2}))?(?:-(\d{2}))?$').firstMatch(s);
    if (m == null) return null;
    return DateTime(
      int.parse(m[1]!),
      int.tryParse(m[2] ?? '') ?? 1,
      int.tryParse(m[3] ?? '') ?? 1,
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String?> _pick(String current) => showDatePicker(
    context: context,
    initialDate: _parse(current) ?? DateTime.now(),
    firstDate: DateTime(1900),
    lastDate: DateTime.now().add(const Duration(days: 1)),
  ).then((d) => d == null ? null : _iso(d));

  Future<void> _changeDate(ReadEntry r, {required bool start}) async {
    final picked = await _pick(start ? r.startedAt : r.finishedAt);
    if (picked == null || !mounted) return;
    await _do(
      (svc) => svc.updateRead(
        r.id,
        startedAt: start ? picked : r.startedAt,
        finishedAt: start ? r.finishedAt : picked,
        outcome: r.outcome,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final svc = WorkEditScope.of(context);
    final canEdit =
        svc != null && svc.available && widget.work.serverId != null;
    final past = [
      for (final r in widget.reads)
        if (r.outcome != 'open') r,
    ];
    final open = [
      for (final r in widget.reads)
        if (r.outcome == 'open') r,
    ];
    if (widget.reads.isEmpty && !canEdit) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('app.shelf.reads'),
            style: theme.textTheme.titleSmall,
          ),
          if (canEdit && past.isNotEmpty)
            Text(
              context.tr('app.shelf.reads_hint'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 8),
          for (final r in open)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${_shown(r.startedAt)} → ${context.tr('app.shelf.reading_now')}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          for (final r in past.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Row(
                    children: [
                      _DateField(
                        label: context.tr('app.shelf.started'),
                        value: _shown(r.startedAt),
                        onTap: canEdit && r.id > 0 && !_busy
                            ? () => _changeDate(r, start: true)
                            : null,
                      ),
                      const SizedBox(width: 12),
                      _DateField(
                        label: context.tr('app.shelf.ended'),
                        value: _shown(r.finishedAt),
                        onTap: canEdit && r.id > 0 && !_busy
                            ? () => _changeDate(r, start: false)
                            : null,
                      ),
                      const Spacer(),
                      PopupMenuButton<String>(
                        key: ValueKey('read-outcome-${r.id}'),
                        enabled: canEdit && r.id > 0 && !_busy,
                        tooltip: context.tr('app.shelf.how_it_ended'),
                        initialValue: r.outcome,
                        onSelected: (v) => _do(
                          (s) => s.updateRead(
                            r.id,
                            startedAt: r.startedAt,
                            finishedAt: r.finishedAt,
                            outcome: v,
                          ),
                        ),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'finished',
                            key: const ValueKey('read-outcome-finished'),
                            child: Text(
                              _cap(
                                context.tr(
                                  'common.read-log.outcome.finished.label',
                                ),
                              ),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'abandoned',
                            key: const ValueKey('read-outcome-abandoned'),
                            child: Text(
                              _cap(
                                context.tr(
                                  'common.read-log.outcome.abandoned.label',
                                ),
                              ),
                            ),
                          ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _cap(
                                  r.outcome == 'abandoned'
                                      ? context.tr(
                                          'common.read-log.outcome.abandoned.label',
                                        )
                                      : context.tr(
                                          'common.read-log.outcome.finished.label',
                                        ),
                                ),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.tertiary,
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down, size: 20),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('common.action.delete.label'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: canEdit && r.id > 0 && !_busy
                            ? () => _do((s) => s.deleteRead(r.id))
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (canEdit)
            TextButton.icon(
              key: const ValueKey('add-read'),
              onPressed: _busy
                  ? null
                  : () => _do(
                      (s) => s.addRead(
                        widget.work,
                        startedAt: '',
                        finishedAt: _iso(DateTime.now()),
                        outcome: 'finished',
                      ),
                    ),
              icon: const Icon(Icons.add),
              label: Text(context.tr('app.shelf.add_read')),
            ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, this.onTap});

  final String label, value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.6,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              decoration: onTap == null ? null : TextDecoration.underline,
              decorationColor: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}
