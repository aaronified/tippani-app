import 'package:flutter/material.dart';

import '../theme/danger.dart';
import 'admin_widgets.dart' show confirmDialog;

import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../listen/listen_scope.dart';
import '../listen/mirror/edition_store.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../library/work_filters.dart' show workStateOf;
import 'status_bar.dart' show workStateColor;
import '../tools/work_details_source.dart';
import '../tools/work_edit_service.dart';
import '../theme/tabler.dart';
import '../theme/icon_sizes.dart';
import '../theme/elevation.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/dialogs.dart';
import '../widgets/fitting_segments.dart';

/// The word the server uses for "in progress" on a work: reading a book, watching a film or show, playing a game.
String activeStatusOf(WorkKind kind) => switch (kind) {
  WorkKind.book || WorkKind.other => 'reading',
  WorkKind.game => 'playing',
  _ => 'watching',
};

/// What a shelf status is called, in the reader's language.
String shelfStatusLabel(
  BuildContext context,
  String status,
) => switch (status) {
  'reading' => context.tr('common.shelf.reading.book.label'),
  'watching' => context.tr('common.shelf.reading.film.label'),
  'playing' => context.tr('common.shelf.playing.book.label'),
  'paused' => context.tr('common.shelf.paused.book.label'),
  'abandoned' => context.tr('common.shelf.abandoned.book.label'),
  'completed' => context.tr('common.field.finished.label'),
  '' => context.tr('app.shelf.not_started'),
  // a status this app has no word for is the server's own word, never a claim that the work is not started; its
  // key is written out as words ("want-to-read-later" is "Want to read later")
  _ => _cap(status.replaceAll(RegExp(r'[-_]+'), ' ').trim()),
};

/// Whether there is a server to keep a shelf on: none where no server is paired, or one was forgotten.
bool _hasServer(BuildContext context) =>
    DetailsScope.of(context) != null &&
    (WorkEditScope.of(context)?.available ?? true);

/// Where the reader is with a work: not started, in progress, paused, abandoned or finished, how far along, and
/// every time it was finished. The server owns the shelf (the same one the web shows), so a change goes there
/// first and the phone keeps the answer; with no server, or for a work the server does not have, it is read-only.
class ShelfCard extends StatefulWidget {
  const ShelfCard({
    super.key,
    required this.work,
    required this.store,
    required this.onChanged,
    this.hasAudio = false,
  });

  final Work work;
  final LibraryStore store;

  /// True when the work has an audiobook on a source: the sheet then has a Book / Audiobook switch.
  final bool hasAudio;

  /// Called after the phone has kept a new status, so the page can read it again.
  final VoidCallback onChanged;

  @override
  State<ShelfCard> createState() => _ShelfCardState();
}

class _ShelfCardState extends State<ShelfCard> {
  bool _busy = false;

  /// The form being shown: 'text' (the book) or 'audio' (the audiobook).
  late String _format = shelfFormatFirst(widget.work.details, widget.hasAudio);
  bool get _audio => _format == 'audio';
  double? _dragging;

  /// What the server last answered, so the sheet shows a change at once, before the page has read it again.
  WorkDetails? _fresh;
  WorkDetails get _d => _fresh ?? widget.work.details;
  String get _statusNow => _audio ? _d.audioStatus : _d.status;
  int get _progressNow => _audio ? _d.audioProgress : _d.progress;
  bool get _twoForms =>
      widget.hasAudio || _d.audioStatus.isNotEmpty || _d.audioReads.isNotEmpty;

  Future<void> _set(String status, {int progress = 0}) async {
    final source = DetailsScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (source == null || _busy) return;
    setState(() => _busy = true);
    try {
      final d = await source.setStatus(
        widget.work,
        status,
        progress: progress,
        format: _format,
      );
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

  String _label(String status) => _audio && status == 'reading'
      ? context.tr('app.shelf.listening')
      : shelfStatusLabel(context, status);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final w = widget.work;
    // a work keeps its server id after the server is forgotten, so the id alone does not say it can be changed
    final server = _hasServer(context);
    final canSet = server && w.serverId != null;
    final active = activeStatusOf(w.kind);
    final status = _statusNow;
    final inProgress = status == active || status == 'paused';
    final options = [active, 'paused', 'abandoned', 'completed'];
    final reads = _audio ? _d.audioReads : _d.textReads;
    final times = _audio ? _d.audioTimesFinished : _d.timesFinished;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // why nothing here can be changed comes first, in the body's own size; the choices are not drawn at all.
          // With no server there is nothing to explain: what is recorded is only shown.
          if (server && !canSet)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                context.tr('app.shelf.the_shelf_is_kept_on_your'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (_twoForms) ...[
            SizedBox(
              width: double.infinity,
              child: FittingSegments<String>(
                buttonKey: const ValueKey('shelf-format'),
                values: const ['text', 'audio'],
                label: (v) => context.tr(
                  v == 'audio' ? 'app.shelf.audiobook' : 'app.shelf.book',
                ),
                icon: (v) => v == 'audio' ? Ti.headphones : Ti.book,
                selected: _format,
                onChanged: (v) => setState(() {
                  _format = v;
                  _dragging = null;
                }),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Icon(Ti.bookmark, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    context.tr('app.status.label'),
                    if (status.isNotEmpty) _label(status),
                    // where there is no bar to show it
                    if (!canSet && inProgress && _progressNow > 0)
                      context.tr('app.shelf.round', {'round': _progressNow}),
                  ].join(' · '),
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
          if (canSet) ...[
            const SizedBox(height: 8),
            ChipWrap(
              children: [
                for (final o in options)
                  ChoiceChip(
                    key: ValueKey('shelf-$o'),
                    label: Text(_label(o)),
                    selected: status == o,
                    onSelected: !_busy
                        ? (_) => _set(
                            o,
                            progress: o == 'completed' ? 100 : _progressNow,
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
                      value: (_dragging ?? _progressNow).toDouble(),
                      max: 100,
                      divisions: 20,
                      label: context.tr('app.shelf.round', {
                        'round': (_dragging ?? _progressNow).round(),
                      }),
                      onChanged: !_busy
                          ? (v) => setState(() => _dragging = v)
                          : null,
                      onChangeEnd: !_busy
                          ? (v) => _set(status, progress: v.round())
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      context.tr('app.shelf.round', {
                        'round': (_dragging ?? _progressNow).round(),
                      }),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (times > 0) ...[
            const SizedBox(height: 8),
            Text(
              times == 1
                  ? context.tr(
                      _audio
                          ? 'app.shelf.listened_once'
                          : 'app.shelf.finished_once',
                    )
                  : context.tr(
                      _audio
                          ? 'app.shelf.listened_n_times'
                          : 'app.shelf.finished_n_times',
                      {'n': times},
                    ),
              style: theme.textTheme.labelLarge,
            ),
          ],
          _ReadsEditor(
            key: ValueKey('reads-$_format'),
            work: w,
            format: _format,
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
    this.pill = false,
  });

  final Work work;
  final LibraryStore store;
  final VoidCallback onChanged;

  /// Draws the small status pill a popup's hero carries instead of the full-size tonal button; it opens the same card.
  final bool pill;

  /// Whether the button has anything to open. With no server nothing can be chosen, so a work with no status and no
  /// reads has no button: it would open an empty sheet.
  static bool offered(BuildContext context, Work work) {
    final d = work.details;
    return _hasServer(context) ||
        d.status.isNotEmpty ||
        d.audioStatus.isNotEmpty ||
        d.reads.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final editions = ListenScope.of(context)?.editions;
    if (editions == null) return _button(context, false);
    return FutureBuilder<List<Edition>>(
      future: editions.editionsOf(work.id),
      builder: (context, snap) => _button(
        context,
        (snap.data ?? const <Edition>[]).any(
          (e) => e.type == EditionType.audio && e.state != EditionState.missing,
        ),
      ),
    );
  }

  Widget _button(BuildContext context, bool hasAudio) {
    final d = work.details;
    final audio = shelfFormatFirst(d, hasAudio) == 'audio';
    final status = audio ? d.audioStatus : d.status;
    final progress = audio ? d.audioProgress : d.progress;
    String name(String s) => audio && s == 'reading'
        ? context.tr('app.shelf.listening')
        : shelfStatusLabel(context, s);
    final label = status.isEmpty
        ? context.tr('app.status.label')
        : progress > 0 && status != 'completed'
        ? '${name(status)} · $progress%'
        : name(status);
    final source = DetailsScope.of(context);
    final edit = WorkEditScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    void open() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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
                hasAudio: hasAudio,
              ),
            ),
          ),
        ),
      ),
    );
    if (pill) {
      // No status is an outline with muted words, so it reads as a place to choose one rather than as a value; a
      // status wears its own colour, the one its strip under a cover wears, so Finished and Paused are not alike.
      final state = workStateOf(status);
      final tone = status.isEmpty ? null : workStateColor(context, state);
      // the word is the state's colour taken most of the way to the page's ink: amber on its own pale wash was too
      // faint to read
      final ink = status.isEmpty
          ? scheme.onSurfaceVariant
          : tone == null
          ? scheme.onSecondaryContainer
          : Color.alphaBlend(scheme.onSurface.withValues(alpha: 0.4), tone);
      // as tall as the format tiles beside it, with a further 6 above and below that is its to press
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            elevation: status.isEmpty ? 0 : Elevation.of(context),
            shadowColor: Elevation.shadowOf(context),
            key: const ValueKey('shelf-button'),
            color: status.isEmpty
                ? Colors.transparent
                : tone == null
                ? scheme.secondaryContainer
                : Color.alphaBlend(
                    tone.withValues(alpha: 0.16),
                    scheme.surface,
                  ),
            shape: StadiumBorder(
              side: status.isEmpty
                  ? BorderSide(color: scheme.outline)
                  : BorderSide.none,
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: open,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: ink, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return FilledButton.tonalIcon(
      key: const ValueKey('shelf-button'),
      icon: Icon(audio ? Ti.headphones : Ti.bookmark),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: open,
    );
  }
}

/// Which form the shelf shows first: the audiobook when it is the one being listened to (or the only one with a
/// status), the book otherwise.
String shelfFormatFirst(WorkDetails d, bool hasAudio) {
  if (d.audioStatus.isEmpty) return 'text';
  if (d.status.isEmpty) return 'audio';
  final live = d.audioStatus == 'reading' || d.audioStatus == 'paused';
  return live && d.status != 'reading' && d.status != 'paused'
      ? 'audio'
      : 'text';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _shown(String date) => date.isEmpty ? '—' : date;

/// The past reads of a work, each one changeable: its dates (a tap opens the date picker), how it ended, and a
/// button to take it out; and "Add a read" for one that was never logged. The read in progress is the shelf
/// status's, so it is listed and not editable. Written through to the server, which keeps the log; with no server
/// the reads are only shown.
class _ReadsEditor extends StatefulWidget {
  const _ReadsEditor({
    super.key,
    required this.work,
    required this.format,
    required this.reads,
    required this.fresh,
    required this.store,
  });

  final Work work;

  /// 'text' or 'audio': whose reads these are.
  final String format;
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
    builder: ownDialogWidth,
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
            context.tr(
              widget.format == 'audio'
                  ? 'app.shelf.listens'
                  : 'app.shelf.reads',
            ),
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
                '${_shown(r.startedAt)} → ${context.tr(widget.format == 'audio' ? 'app.shelf.listening_now' : 'app.shelf.reading_now')}',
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
                  // one line where it fits; at large text or on a narrow phone, how it ended goes under the dates
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 4,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            _DateField(
                              label: context.tr('app.shelf.started'),
                              value: _shown(r.startedAt),
                              onTap: canEdit && r.id > 0 && !_busy
                                  ? () => _changeDate(r, start: true)
                                  : null,
                            ),
                            _DateField(
                              label: context.tr('app.shelf.ended'),
                              value: _shown(r.finishedAt),
                              onTap: canEdit && r.id > 0 && !_busy
                                  ? () => _changeDate(r, start: false)
                                  : null,
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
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
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: theme.colorScheme.tertiary,
                                          ),
                                    ),
                                    if (canEdit)
                                      const Icon(
                                        Ti.chevronDown,
                                        size: IconSizes.dense,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (canEdit)
                              IconButton(
                                tooltip: context.tr(
                                  'common.action.delete.label',
                                ),
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Ti.trash,
                                  size: IconSizes.dense,
                                  color: dangerColor(context),
                                ),
                                onPressed: r.id > 0 && !_busy
                                    ? () async {
                                        if (await confirmDialog(
                                          context,
                                          title: context.tr(
                                            'app.read.delete_title',
                                          ),
                                          body: context.tr(
                                            'app.read.delete_body',
                                          ),
                                          yes: context.tr(
                                            'common.action.delete.label',
                                          ),
                                          danger: true,
                                        )) {
                                          await _do((s) => s.deleteRead(r.id));
                                        }
                                      }
                                    : null,
                              ),
                          ],
                        ),
                      ],
                    ),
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
                        format: widget.format,
                      ),
                    ),
              icon: const Icon(Ti.plus),
              label: Text(
                context.tr(
                  widget.format == 'audio'
                      ? 'app.shelf.add_listen'
                      : 'app.shelf.add_read',
                ),
              ),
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
