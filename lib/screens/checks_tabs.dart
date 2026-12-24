import 'package:flutter/material.dart';

import '../api/cached_read.dart';
import '../api/server_call.dart';
import '../checks/checks_service.dart';
import 'library_widgets.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import 'background_queue.dart';
import '../theme/icon_sizes.dart';
import '../widgets/edge_fade_row.dart';
import '../theme/elevation.dart';

/// Reads something from the server and draws it, with the same loading, failure and retry for every tab.
class _Loader<T> extends StatefulWidget {
  const _Loader({
    super.key,
    required this.load,
    required this.builder,
    this.unavailable,
  });

  final Future<T> Function() load;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;
  final Widget? unavailable;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  T? _data;
  String? _problem;
  bool _loading = true;
  final _reads = CachedRead();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read a
  /// tab asks for after an accept, an ignore or a fix, which never answers from the phone: a finding the reader
  /// just dealt with must not come back.
  Future<void> _reload({bool live = false}) => _reads.run<T>(
    load: widget.load,
    alive: () => mounted,
    haveCopy: _data != null,
    live: live,
    draw: (d) => setState(() {
      _data = d;
      _problem = null;
      _loading = false;
    }),
    fail: (e) => setState(() {
      _problem = problemText(e);
      _loading = false;
    }),
  );

  @override
  Widget build(BuildContext context) {
    if (_data != null) {
      return Column(
        children: [
          Expanded(
            child: widget.builder(
              context,
              _data as T,
              () => _reload(live: true),
            ),
          ),
        ],
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _problem ?? context.tr('app.checks_tabs.something_went_wrong'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                setState(() => _loading = true);
                _reload();
              },
              child: Text(context.tr('common.source.retry')),
            ),
          ],
        ),
      ),
    );
  }
}

/// [text] with the first [mark] drawn highlighted.
Widget markedText(
  BuildContext context,
  String text,
  String mark, {
  TextStyle? style,
  int? maxLines,
}) {
  final scheme = Theme.of(context).colorScheme;
  final base = style ?? Theme.of(context).textTheme.bodyMedium;
  final i = mark.isEmpty ? -1 : text.indexOf(mark);
  if (i < 0) {
    return Text(
      text,
      style: base,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
  return Text.rich(
    TextSpan(
      style: base,
      children: [
        TextSpan(text: text.substring(0, i)),
        TextSpan(
          text: mark,
          style: TextStyle(
            backgroundColor: scheme.tertiaryContainer,
            color: scheme.onTertiaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
        TextSpan(text: text.substring(i + mark.length)),
      ],
    ),
    maxLines: maxLines,
    overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
  );
}

/// The height of one line of the default text style, for an icon that sits on the first line of a text.
double _lineHeight(BuildContext context) {
  final style = DefaultTextStyle.of(context).style;
  return (style.fontSize ?? 14) * (style.height ?? 1.2);
}

/// A snippet the server marked with « and » around the match: drawn with the match highlighted and the marks gone.
Widget guillemetText(BuildContext context, String snippet, {int maxLines = 4}) {
  final a = snippet.indexOf('«');
  final b = snippet.indexOf('»', a + 1);
  if (a < 0 || b < 0) {
    return Text(snippet, maxLines: maxLines, overflow: TextOverflow.ellipsis);
  }
  final scheme = Theme.of(context).colorScheme;
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(text: snippet.substring(0, a)),
        TextSpan(
          text: snippet.substring(a + 1, b).isEmpty
              ? '␣'
              : snippet.substring(a + 1, b),
          style: TextStyle(
            backgroundColor: scheme.tertiaryContainer,
            color: scheme.onTertiaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
        TextSpan(text: snippet.substring(b + 1)),
      ],
    ),
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
  );
}

void _say(BuildContext context, String m) {
  if (m.isEmpty) return;
  final s = ScaffoldMessenger.of(context);
  s.clearSnackBars();
  s.showSnackBar(SnackBar(content: Text(m)));
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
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
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return yes == true;
}

const _batchMax = 500;

List<List<T>> _chunks<T>(List<T> all, int n) => [
  for (var i = 0; i < all.length; i += n)
    all.sublist(i, i + n > all.length ? all.length : i + n),
];

String _kindLabel(String kind) => switch (kind) {
  'book' => tx('app.checks_tabs.book_quote'),
  'screen' => tx('app.checks_tabs.film_or_show_quote'),
  _ => tx('app.checks_tabs.quote_on_its_own'),
};

// ============================================================ stray marks

/// Quotes that carry something that came from the page and not the writer (a footnote number, a soft hyphen, a
/// doubled space): see each, fix it where the fix is safe, or say it is meant.
class StrayMarksTab extends StatefulWidget {
  const StrayMarksTab({
    super.key,
    required this.service,
    required this.onChanged,
  });

  final ChecksService service;
  final Future<void> Function() onChanged;

  @override
  State<StrayMarksTab> createState() => _StrayMarksTabState();
}

class _StrayMarksTabState extends State<StrayMarksTab>
    with QuietActions<StrayMarksTab> {
  bool _ignored = false;
  String _rule = 'all';
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    if (!widget.service.available) return const _NeedsServer();
    return _Loader<CleanupScan>(
      key: ValueKey(_ignored),
      load: () => widget.service.cleanup(ignored: _ignored),
      builder: (context, scan, reload) {
        // the quiet re-read after the queue empties: the list stays up while it goes
        reloadQuietly = reload;
        return _body(context, scan);
      },
    );
  }

  Widget _body(BuildContext context, CleanupScan scan) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // rows the reader has answered are gone at once; the server catches up behind them
    bool shown(CleanupItem it, CleanupFinding f) =>
        !isHidden(CleanupTarget(it, f).key);
    final open =
        scan.open -
        hiddenTo('fixed') -
        hiddenTo('ignored') +
        hiddenTo('restored');
    final ignoredCount =
        scan.ignored + hiddenTo('ignored') - hiddenTo('restored');
    final hits = <String, int>{};
    for (final it in scan.items) {
      for (final f in it.findings) {
        if (shown(it, f)) hits[f.rule] = (hits[f.rule] ?? 0) + 1;
      }
    }
    final chips = [
      for (final r in scan.rules)
        if (hits.containsKey(r)) r,
    ];
    final listed = hits.values.fold<int>(0, (a, b) => a + b);
    final total = _ignored ? ignoredCount : open;
    final rule = chips.contains(_rule) ? _rule : 'all';
    final items = [
      for (final it in scan.items)
        if (it.findings.any(
          (f) => shown(it, f) && (rule == 'all' || f.rule == rule),
        ))
          it,
    ];
    final targets = <CleanupTarget>[
      for (final it in items)
        for (final f in it.findings)
          if (shown(it, f) && (rule == 'all' || f.rule == rule))
            CleanupTarget(it, f),
    ];
    final groups = <String, List<CleanupItem>>{};
    for (final it in items) {
      final key = it.kind == 'quote' ? 'quote' : '${it.kind}:${it.workId}';
      (groups[key] ??= []).add(it);
    }

    Future<void> answer(
      List<CleanupTarget> ts, {
      required bool fix,
      bool? ignore,
    }) async {
      final to = fix
          ? 'fixed'
          : ignore!
          ? 'ignored'
          : 'restored';
      _picked.clear();
      act(
        [for (final t in ts) t.key],
        to,
        () async {
          var applied = 0, stale = 0, dup = 0;
          for (final part in _chunks(ts, _batchMax)) {
            if (fix) {
              final r = await widget.service.cleanupAccept(part);
              applied += r.applied;
              stale += r.stale;
              dup += r.duplicates;
            } else {
              await widget.service.cleanupIgnore(part, ignore: ignore!);
            }
          }
          if (!mounted) return;
          _say(
            this.context,
            fix
                ? ChangeResult(
                    applied: applied,
                    stale: stale,
                    duplicates: dup,
                  ).words
                : ignore!
                ? tx('app.checks_tabs.ignored_n', {'n': ts.length})
                : tx('app.checks_tabs.restored_n', {'n': ts.length}),
          );
          if (fix) await widget.onChanged();
        },
        errorWords: (e) => e is ServerException ? e.message : null,
        onError: (m) => _say(this.context, m),
      );
    }

    final fixable = [
      for (final t in targets)
        if (t.finding.fixable && !t.finding.ignored) t,
    ];
    final chosen = [
      for (final t in targets)
        if (_picked.contains(t.key)) t,
    ];
    final unfixable = [
      for (final t in targets)
        if (!t.finding.fixable && !t.finding.ignored) t,
    ].length;

    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, chosen.isEmpty ? 32 : 100),
          children: [
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(
                          context.tr('app.checks_tabs.to_look_at_open', {
                            'open': countText(open),
                          }),
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(
                          context.tr('app.checks_tabs.ignored_ignored', {
                            'ignored': countText(ignoredCount),
                          }),
                        ),
                      ),
                    ],
                    selected: {_ignored},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() {
                      _ignored = s.single;
                      _picked.clear();
                      _rule = 'all';
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('app.checks_tabs.quotes_can_carry_things_that_came'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            // the tab and the switch count everything waiting; this says how much of it is on the screen
            if (listed < total || scan.truncated)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  listed < total
                      ? context.tr('app.checks_tabs.shown_of_total', {
                          'shown': listed,
                          'total': total,
                        })
                      : context.tr(
                          'app.checks_tabs.your_library_is_large_so_only',
                        ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (chips.length > 1) ...[
              const SizedBox(height: 8),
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
                            context.tr('app.checks_tabs.all_x', {
                              'x': countText(listed),
                            }),
                          ),
                          selected: rule == 'all',
                          onSelected: (_) => setState(() => _rule = 'all'),
                        ),
                      ),
                      for (final r in chips)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${cleanupRuleWords[r]?.$1 ?? r} (${countText(hits[r]!)})',
                            ),
                            selected: rule == r,
                            onSelected: (_) => setState(() => _rule = r),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (!_ignored && fixable.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      if (await _confirm(
                        context,
                        tx('app.checks_tabs.fix_all_n_2', {
                          'n': fixable.length,
                        }),
                        context.tr(
                          'app.checks_tabs.each_is_rewritten_as_shown_the',
                        ),
                        context.tr('app.checks_tabs.fix_all'),
                      )) {
                        await answer(fixable, fix: true);
                      }
                    },
                    icon: const Icon(Ti.wand),
                    label: Text(
                      context.tr('app.checks_tabs.fix_all_n', {
                        'n': fixable.length,
                      }),
                    ),
                  ),
                ),
              ),
            if (!_ignored && fixable.isNotEmpty && unfixable > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  trn('app.checks_tabs.no_auto_fix_count', unfixable),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (items.isEmpty)
              SizedBox(
                height: 360,
                child: EmptyState(
                  icon: Ti.circleCheck,
                  title: _ignored
                      ? context.tr('app.checks_tabs.nothing_ignored')
                      : context.tr('app.checks_tabs.no_stray_marks'),
                  hint: _ignored
                      ? context.tr(
                          'app.checks_tabs.marks_you_say_are_meant_stay',
                        )
                      : context.tr(
                          'app.checks_tabs.nothing_in_your_quotes_looks_like',
                        ),
                ),
              ),
            for (final g in groups.values) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Text(
                  g.first.kind == 'quote'
                      ? context.tr('app.checks_tabs.quotes_on_their_own')
                      : g.first.workTitle,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              for (final it in g)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _kindLabel(it.kind),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        for (final f in it.findings)
                          if (shown(it, f) && (rule == 'all' || f.rule == rule))
                            _FindingRow(
                              item: it,
                              finding: f,
                              selected: _picked.contains(
                                CleanupTarget(it, f).key,
                              ),
                              onSelect: (on) => setState(() {
                                final k = CleanupTarget(it, f).key;
                                on ? _picked.add(k) : _picked.remove(k);
                              }),
                              onFix: () =>
                                  answer([CleanupTarget(it, f)], fix: true),
                              onIgnore: (ig) => answer(
                                [CleanupTarget(it, f)],
                                fix: false,
                                ignore: ig,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
        if (chosen.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              elevation: Elevation.of(context, Lift.floating),
              shadowColor: Elevation.shadowOf(context),
              color: scheme.surfaceContainerHigh,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.tr('common.selection.clear.aria'),
                        icon: const Icon(Ti.x),
                        onPressed: () => setState(_picked.clear),
                      ),
                      Expanded(
                        child: Text(
                          context.tr('common.selection.count.one', {
                            'n': chosen.length,
                          }),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            answer(chosen, fix: false, ignore: !_ignored),
                        child: Text(
                          _ignored
                              ? context.tr('common.action.restore.label')
                              : context.tr('cleanup.ignore.label'),
                        ),
                      ),
                      if (!_ignored)
                        FilledButton(
                          onPressed: chosen.every((t) => !t.finding.fixable)
                              ? null
                              : () => answer([
                                  for (final t in chosen)
                                    if (t.finding.fixable) t,
                                ], fix: true),
                          child: Text(context.tr('app.checks_tabs.fix')),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        _WorkingLine(queue: queue),
      ],
    );
  }
}

class _FindingRow extends StatelessWidget {
  const _FindingRow({
    required this.item,
    required this.finding,
    required this.selected,
    required this.onSelect,
    required this.onFix,
    required this.onIgnore,
  });

  final CleanupItem item;
  final CleanupFinding finding;
  final bool selected;
  final ValueChanged<bool> onSelect;
  final VoidCallback onFix;
  final ValueChanged<bool> onIgnore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final words = cleanupRuleWords[finding.rule];
    final field = switch (finding.field) {
      'quote' => context.tr('common.field.quote.label'),
      'note' => context.tr('common.field.note.label'),
      'translation' => context.tr('common.field.translation.label'),
      final other when other.isEmpty => '',
      final other => '${other[0].toUpperCase()}${other.substring(1)}',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: selected,
            onChanged: (v) => onSelect(v ?? false),
            visualDensity: VisualDensity.compact,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  finding.count > 1
                      ? context.tr('app.checks_tabs.rule_field_places', {
                          'rule': words?.$1 ?? finding.rule,
                          'field': field,
                          'places': countWords('place', finding.count),
                        })
                      : context.tr('app.checks_tabs.rule_field', {
                          'rule': words?.$1 ?? finding.rule,
                          'field': field,
                        }),
                  style: theme.textTheme.labelLarge,
                ),
                if (words != null)
                  Text(
                    words.$2,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 6),
                guillemetText(context, finding.snippet),
                if (finding.afterSnippet.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // As tall as the text's first line, so the arrow is centred on it.
                      SizedBox(
                        height: _lineHeight(context),
                        child: Center(
                          child: Icon(
                            Ti.cornerDownRight,
                            size: IconSizes.inline,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: guillemetText(context, finding.afterSnippet),
                      ),
                    ],
                  ),
                ],
                if (!finding.fixable && !finding.ignored)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      context.tr('app.checks_tabs.no_auto_fix'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    if (finding.fixable && !finding.ignored)
                      TextButton(
                        onPressed: onFix,
                        child: Text(context.tr('app.checks_tabs.fix')),
                      ),
                    TextButton(
                      onPressed: () => onIgnore(!finding.ignored),
                      child: Text(
                        finding.ignored
                            ? context.tr('common.action.restore.label')
                            : context.tr('cleanup.ignore.label'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================ corrections

/// Quotes whose words differ from the file the server holds for their work, grouped by how they differ.
class CorrectionsTab extends StatefulWidget {
  const CorrectionsTab({
    super.key,
    required this.service,
    required this.onChanged,
  });

  final ChecksService service;
  final Future<void> Function() onChanged;

  @override
  State<CorrectionsTab> createState() => _CorrectionsTabState();
}

class _CorrectionsTabState extends State<CorrectionsTab>
    with QuietActions<CorrectionsTab> {
  String _bucket = 'all';

  static String _key(Correction p) => '${p.kind}:${p.id}';

  Future<void> _answer(
    List<Correction> items, {
    required bool accept,
    String? bucket,
    bool bulk = false,
  }) async {
    act(
      [for (final p in items) _key(p)],
      accept ? 'fixed' : 'ignored',
      () async {
        var applied = 0, stale = 0, skipped = 0, edited = 0, dup = 0;
        for (final part in _chunks(items, 5000)) {
          if (accept) {
            final r = await widget.service.correctionsAccept(
              bucket ?? part.first.bucket,
              part,
              bulk: bulk,
            );
            applied += r.applied;
            stale += r.stale;
            skipped += r.skipped;
            edited += r.skippedEdited;
            dup += r.duplicates;
          } else {
            await widget.service.correctionsIgnore(part);
          }
        }
        if (!mounted) return;
        _say(
          context,
          accept
              ? ChangeResult(
                  applied: applied,
                  stale: stale,
                  skipped: skipped,
                  skippedEdited: edited,
                  duplicates: dup,
                ).words
              : context.tr('app.checks_tabs.ignored_n', {'n': items.length}),
        );
        if (accept) await widget.onChanged();
      },
      errorWords: (e) => e is ServerException ? e.message : null,
      onError: (m) => _say(context, m),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.service.available) return const _NeedsServer();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _Loader<CorrectionsScan>(
      load: widget.service.corrections,
      builder: (context, scan, reload) {
        reloadQuietly = reload;
        final proposals = [
          for (final p in scan.proposals)
            if (!isHidden(_key(p))) p,
        ];
        if (proposals.isEmpty && scan.wrongFile.isEmpty) {
          return EmptyState(
            icon: Ti.circleCheck,
            title: context.tr('app.checks_tabs.nothing_differs'),
            hint: context.tr('app.checks_tabs.where_a_quote_differs_from_the'),
          );
        }
        final byBucket = <String, List<Correction>>{};
        for (final p in proposals) {
          (byBucket[p.bucket] ??= []).add(p);
        }
        final order = [
          for (final b in correctionBuckets.keys)
            if (byBucket.containsKey(b)) b,
          for (final b in byBucket.keys)
            if (!correctionBuckets.containsKey(b)) b,
        ];
        final bucket = order.contains(_bucket) ? _bucket : 'all';
        final shown = bucket == 'all' ? order : [bucket];
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  context.tr('app.checks_tabs.a_work_s_attached_file_knows'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                for (final w in scan.wrongFile)
                  SurfaceCard(
                    color: scheme.errorContainer,
                    margin: const EdgeInsets.only(top: 12),
                    child: ListTile(
                      leading: Icon(
                        Ti.alertTriangle,
                        color: scheme.onErrorContainer,
                      ),
                      title: Text(
                        trn('app.checks_tabs.work_title_differing', w.total, {
                          'work_title': w.workTitle,
                          'differing': w.differing,
                          'total': w.total,
                        }),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                      subtitle: Text(
                        context.tr(
                          w.kind == 'book'
                              ? 'app.checks_tabs.the_attached_file_is_probably_not'
                              : 'app.checks_tabs.wrong_file_screen',
                        ),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                if (order.length > 1) ...[
                  const SizedBox(height: 8),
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
                                context.tr('app.checks_tabs.all_n', {
                                  'n': proposals.length,
                                }),
                              ),
                              selected: bucket == 'all',
                              onSelected: (_) =>
                                  setState(() => _bucket = 'all'),
                            ),
                          ),
                          for (final b in order)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  '${correctionBuckets[b]?.$1 ?? b} (${byBucket[b]!.length})',
                                ),
                                selected: bucket == b,
                                onSelected: (_) => setState(() => _bucket = b),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                for (final b in shown) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            correctionBuckets[b]?.$1 ?? b,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final rows = byBucket[b]!;
                            final edited = rows.where((r) => r.edited).length;
                            if (await _confirm(
                              context,
                              tx('app.checks_tabs.accept_all_n', {
                                'n': rows.length,
                              }),
                              [
                                correctionBuckets[b]?.$2 ?? '',
                                edited > 0
                                    ? context.tr(
                                        'app.checks_tabs.takes_file_words_edited',
                                        {'n': edited},
                                      )
                                    : context.tr(
                                        'app.checks_tabs.takes_file_words',
                                      ),
                              ].join('\n\n'),
                              context.tr('app.checks_tabs.accept_all'),
                            )) {
                              await _answer(
                                rows,
                                accept: true,
                                bucket: b,
                                bulk: true,
                              );
                            }
                          },
                          child: Text(
                            context.tr('found.accept.all', {
                              'n': byBucket[b]!.length,
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                    child: Text(
                      correctionBuckets[b]?.$2 ?? '',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final p in byBucket[b]!)
                    SurfaceCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (p.workTitle.isNotEmpty)
                              Text(
                                p.workTitle,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              context.tr('corrections.yours'),
                              style: theme.textTheme.labelSmall,
                            ),
                            markedText(context, p.quote, p.from, maxLines: 6),
                            const SizedBox(height: 8),
                            Text(
                              context.tr('app.checks_tabs.the_file_s'),
                              style: theme.textTheme.labelSmall,
                            ),
                            markedText(context, p.proposed, p.to, maxLines: 6),
                            if (p.edited)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  context.tr(
                                    'app.checks_tabs.you_edited_this_quote_yourself',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            CheckCardActions(
                              children: [
                                TextButton(
                                  onPressed: () => _answer([p], accept: false),
                                  child: Text(
                                    context.tr('cleanup.ignore.label'),
                                  ),
                                ),
                                FilledButton.tonal(
                                  onPressed: () => _answer([p], accept: true),
                                  child: Text(
                                    context.tr(
                                      'app.checks_tabs.use_the_file_s',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
            _WorkingLine(queue: queue),
          ],
        );
      },
    );
  }
}

// ============================================================ times and places

/// The times a film or show's subtitle file proposes for its lines, and the chapters and places a book's file
/// proposes for its highlights.
class LocatorsTab extends StatefulWidget {
  const LocatorsTab({
    super.key,
    required this.service,
    required this.onChanged,
  });

  final ChecksService service;
  final Future<void> Function() onChanged;

  @override
  State<LocatorsTab> createState() => _LocatorsTabState();
}

class _LocatorsTabState extends State<LocatorsTab>
    with QuietActions<LocatorsTab> {
  static String _key(LocatorProposal p) => '${p.kind}:${p.id}';

  Future<void> _answer(
    List<LocatorProposal> items, {
    required bool accept,
    String bucket = 'exact',
  }) async {
    act(
      [for (final p in items) _key(p)],
      accept ? 'fixed' : 'ignored',
      () async {
        var applied = 0, stale = 0, skipped = 0;
        for (final part in _chunks(items, 5000)) {
          if (accept) {
            final r = await widget.service.locatorsAccept(bucket, part);
            applied += r.applied;
            stale += r.stale;
            skipped += r.skipped;
          } else {
            await widget.service.locatorsIgnore(part);
          }
        }
        if (!mounted) return;
        _say(
          context,
          accept
              ? ChangeResult(
                  applied: applied,
                  stale: stale,
                  skipped: skipped,
                ).words
              : context.tr('app.checks_tabs.ignored_n', {'n': items.length}),
        );
        if (accept) await widget.onChanged();
      },
      errorWords: (e) => e is ServerException ? e.message : null,
      onError: (m) => _say(context, m),
    );
  }

  String _where(LocatorProposal p, {required bool proposed}) {
    final v = proposed ? p.proposed : p.current;
    final end = proposed ? p.proposedEnd : p.currentEnd;
    final chapter = proposed ? p.proposedChapter : p.currentChapter;
    final text = [
      if (chapter.isNotEmpty) chapter,
      if (v.isNotEmpty) end.isNotEmpty ? '$v – $end' : v,
    ].join(' · ');
    return text.isEmpty
        ? tx(
            p.isBook
                ? 'app.checks_tabs.no_location'
                : 'app.checks_tabs.no_time',
          )
        : text;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.service.available) return const _NeedsServer();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _Loader<List<LocatorProposal>>(
      load: widget.service.locators,
      builder: (context, loaded, reload) {
        reloadQuietly = reload;
        final all = [
          for (final p in loaded)
            if (!isHidden(_key(p))) p,
        ];
        if (all.isEmpty) {
          return EmptyState(
            icon: Ti.circleCheck,
            title: context.tr('app.checks_tabs.nothing_proposed'),
            hint: context.tr(
              'app.checks_tabs.a_subtitle_file_knows_when_each_2',
            ),
          );
        }
        final exact = [
          for (final p in all)
            if (p.bucket == 'exact') p,
        ];
        final review = [
          for (final p in all)
            if (p.bucket != 'exact') p,
        ];
        Widget section(
          String title,
          String note,
          List<LocatorProposal> rows,
          String bucket,
        ) {
          if (rows.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleSmall),
                    ),
                    TextButton(
                      onPressed: () async {
                        if (await _confirm(
                          context,
                          tx('app.checks_tabs.accept_all_n', {
                            'n': rows.length,
                          }),
                          context.tr(
                            'app.checks_tabs.each_quote_takes_the_file_s',
                          ),
                          context.tr('app.checks_tabs.accept_all'),
                        )) {
                          await _answer(rows, accept: true, bucket: bucket);
                        }
                      },
                      child: Text(
                        context.tr('found.accept.all', {'n': rows.length}),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final p in rows)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            p.workTitle,
                            if (p.season > 0 || p.episode > 0)
                              'S${p.season}·E${p.episode}',
                          ].where((s) => s.isNotEmpty).join('  '),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          p.quote,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr('app.checks_tabs.now_x', {
                                  'x': _where(p, proposed: false),
                                }),
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            const Icon(Ti.arrowRight, size: IconSizes.inline),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('app.checks_tabs.file_says_x', {
                                  'x': _where(p, proposed: true),
                                }),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (p.evidence.isNotEmpty && p.bucket != 'exact')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              context.tr('app.checks_tabs.evidence', {
                                'evidence': p.evidence,
                              }),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        CheckCardActions(
                          children: [
                            TextButton(
                              onPressed: () => _answer([p], accept: false),
                              child: Text(context.tr('cleanup.ignore.label')),
                            ),
                            FilledButton.tonal(
                              onPressed: () =>
                                  _answer([p], accept: true, bucket: bucket),
                              child: Text(
                                p.isBook
                                    ? context.tr('locators.accept.tip.place')
                                    : context.tr('locators.accept.tip'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        }

        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  context.tr('app.checks_tabs.a_subtitle_file_knows_when_each'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                section(
                  context.tr('app.checks_tabs.exact_matches_n', {
                    'n': exact.length,
                  }),
                  context.tr('locators.exact.note'),
                  exact,
                  'exact',
                ),
                section(
                  context.tr('app.checks_tabs.worth_a_look_n', {
                    'n': review.length,
                  }),
                  context.tr('app.checks_tabs.a_near_match_the_file_s'),
                  review,
                  'review',
                ),
              ],
            ),
            _WorkingLine(queue: queue),
          ],
        );
      },
    );
  }
}

class _NeedsServer extends StatelessWidget {
  const _NeedsServer();

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Ti.cloudOff,
    title: context.tr('app.checks_tabs.this_needs_your_server'),
    hint: context.tr('app.checks_tabs.pair_this_phone_in_settings_and'),
  );
}

/// A thin progress line at the top of a tab while its queued changes are being sent. It only shows; it never blocks.
class _WorkingLine extends StatelessWidget {
  const _WorkingLine({required this.queue});

  final BackgroundQueue queue;

  @override
  Widget build(BuildContext context) => Positioned(
    top: 0,
    left: 0,
    right: 0,
    child: IgnorePointer(
      child: ListenableBuilder(
        listenable: queue,
        builder: (context, _) =>
            queue.working ? const LinearProgressIndicator() : const SizedBox(),
      ),
    ),
  );
}
