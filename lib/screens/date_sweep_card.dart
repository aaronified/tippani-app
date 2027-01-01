import 'dart:async';

import 'package:flutter/material.dart';

import '../admin/admin_service.dart' show JobInfo;
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../library/models.dart';
import '../metadata/date_sweep.dart';
import '../text/human_date.dart';
import '../text/partial_date.dart';
import '../text/text_direction.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/group_card.dart';
import '../widgets/info_dot.dart';
import '../widgets/problem_note.dart';
import '../widgets/section_heading.dart';

/// The outcomes, in the order a reader has something to do about them, and how many of each are drawn before the rest
/// are asked for: the same as the web's card.
const _shown = {
  'filled': 20,
  'disagree': 50,
  'failed': 20,
  'none': 5,
  'unlinked': 5,
};

/// The counts the last run's line says, in the web's order.
const _summed = ['filled', 'disagree', 'none', 'unlinked', 'kept', 'failed'];

const _sources = {
  'epub',
  'mobi',
  'txt',
  'grimmory',
  'abs',
  'google',
  'isbn',
  'tvdb',
  'tmdb',
  'igdb',
  'openlibrary',
  'amazon',
  'imdb',
  'pdf',
};

/// What the date sweep's card shows, kept by the screen rather than the card, so that scrolling the card away or
/// changing tabs loses nothing. A run that is being watched is followed to its end even after the screen has closed,
/// so its dates still reach the phone.
class DateSweepRun extends ChangeNotifier {
  DateSweepRun(
    this.service, {
    this.onDone,
    this.every = const Duration(seconds: 2),
  });

  /// How many reads in a row may fail before the run is left to the server.
  static const _patience = 10;

  final DateSweepService service;

  /// Brings the phone's copy up to date after the server changed works.
  final Future<void> Function()? onDone;
  final Duration every;

  /// The job waiting or running, and the last that left a list, with its list.
  JobInfo? live;
  ({JobInfo job, List<DatedWork> works})? last;

  /// The phone's works by (book or not, the server's id).
  Map<(bool, int), Work> phone = const {};

  String error = '';
  bool starting = false, open = false;

  /// The outcomes shown whole.
  final whole = <String>{};

  bool _gone = false;

  bool get busy => starting || live != null;

  void toggle() {
    open = !open;
    notifyListeners();
  }

  void showAll(String outcome) {
    whole.add(outcome);
    notifyListeners();
  }

  /// What the server holds already: a run under way is followed, else the last list is read. A server that cannot be
  /// asked leaves the card with its button, and the press says what is wrong.
  Future<void> load() async {
    try {
      final running = await service.current();
      if (running != null) return await _follow(running);
      final ended = await service.lastEnded();
      if (ended == null) return;
      await _read(ended);
      // a run that ended while nobody watched: its dates may not be on the phone yet
      final behind = (last?.works ?? const <DatedWork>[]).any((w) {
        final mine = phone[(w.isBook, w.id)];
        return w.outcome == 'filled' &&
            mine != null &&
            mine.monthDay.isEmpty &&
            !mine.monthDayMine;
      });
      if (behind) await _pull();
    } on ServerException {
      // the card still offers the run
    }
  }

  Future<void> start() async {
    if (busy) return;
    starting = true;
    error = '';
    notifyListeners();
    try {
      final job = await service.start();
      if (job != null) unawaited(_follow(job));
    } on ServerException catch (e) {
      // the server refuses the same job twice (409): the one already there is shown instead
      final running = e.status == 409 ? await _running() : null;
      if (running != null) {
        unawaited(_follow(running));
      } else {
        error = e.message;
      }
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<JobInfo?> _running() async {
    try {
      return await service.current();
    } on ServerException {
      return null;
    }
  }

  Future<void> _follow(JobInfo job) async {
    var now = job;
    var misses = 0;
    live = now;
    notifyListeners();
    while (now.live) {
      await Future<void>.delayed(every);
      try {
        final read = await service.job(now.id);
        if (read == null) break;
        now = read;
        misses = 0;
      } on ServerException catch (e) {
        if (++misses < _patience && e.status != 404) continue;
        error = e.message;
        break;
      }
      live = now;
      notifyListeners();
    }
    live = null;
    // given up on: the server goes on with it, and the next visit finds it
    if (now.live) return notifyListeners();
    if (now.state == 'failed' || now.state == 'interrupted') {
      error = now.error.isEmpty
          ? tx('error.dates.failed')
          : serverWords(now.error);
    } else {
      try {
        await _read(now);
        open = last?.job.id == now.id;
      } on ServerException catch (e) {
        // a run stopped before it began keeps no list, which is nothing to say
        if (now.state == 'succeeded') error = e.message;
      }
    }
    notifyListeners();
    await _pull();
  }

  Future<void> _read(JobInfo job) async {
    final works = await service.works(job.id);
    if (works == null) return;
    phone = await service.phoneWorks();
    last = (job: job, works: works);
    whole.clear();
    notifyListeners();
  }

  Future<void> _pull() async {
    await onDone?.call();
    // the pull may have brought works the phone did not have, which can now be opened
    phone = await service.phoneWorks();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_gone) super.notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The server's card of missing dates, on the app's list of works that lack something: one press starts the sweep, and
/// the card shows what happened to each work.
class DateSweepCard extends StatelessWidget {
  const DateSweepCard({super.key, required this.run, this.onOpenWork});

  final DateSweepRun run;
  final void Function(BuildContext context, Work work)? onOpenWork;

  static String _source(String slug) =>
      _sources.contains(slug) ? tx('dates.source.$slug') : slug;

  static String _names(List<String> slugs) =>
      {for (final s in slugs) _source(s)}.join(', ');

  static String _date(int year, String md) {
    final d = PartialDate.ofWork(year, md);
    return d == null ? '' : dateWords(d);
  }

  /// What one work's line says beneath its name.
  static String _detail(DatedWork w) => switch (w.outcome) {
    'filled' => tx('dates.row.filled', {
      'date': _date(w.year, w.md),
      'source': _source(w.source),
    }),
    'disagree' => tx('dates.row.disagree', {
      'year': _date(w.year, ''),
      'other': _date(w.sourceYear, w.sourceMd),
      'source': _source(w.source),
    }),
    'failed' => [
      for (final p in w.problems)
        tx('dates.row.problem', {
          'source': _source(p.source),
          'why': serverWords(p.why),
        }),
    ].join(' · '),
    'unlinked' =>
      w.cannot.isEmpty
          ? tx('dates.row.unlinked')
          : tx('dates.row.cannot', {'sources': _names(w.cannot)}),
    _ =>
      w.asked.isEmpty
          ? tx('dates.row.changed')
          : tx('dates.row.none', {'sources': _names(w.asked)}),
  };

  String _summary(BuildContext context, JobInfo job) {
    final counts = [
      for (final k in _summed)
        if ((job.counts[k] ?? 0) > 0)
          trn('settings.jobs.count.$k', job.counts[k]!),
    ];
    final when = job.finishedAt ?? job.createdAt;
    if (counts.isEmpty || when == null) return context.tr('dates.nothing');
    return context.tr('dates.summary', {
      'when': humanDay(when),
      'counts': counts.join(' · '),
    });
  }

  List<Widget> _group(BuildContext context, String outcome) {
    final rows = [
      for (final w in run.last!.works)
        if (w.outcome == outcome) w,
    ];
    if (rows.isEmpty) return const [];
    final drawn = run.whole.contains(outcome)
        ? rows
        : rows.take(_shown[outcome]!).toList();
    return [
      Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Text(
          inCapitals(
            '${context.tr('dates.group.$outcome')} · '
            '${countText(rows.length)} ${trn('dates.word.work', rows.length)}',
          ),
          style: headingStyle(context, context.tr('dates.group.$outcome')),
        ),
      ),
      for (final w in drawn) _row(context, w),
      if (drawn.length < rows.length)
        TextButton(
          onPressed: () => run.showAll(outcome),
          child: Text(context.tr('dates.more', {'n': rows.length})),
        ),
    ];
  }

  Widget _row(BuildContext context, DatedWork w) {
    final mine = run.phone[(w.isBook, w.id)];
    final open = onOpenWork;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: LibraryText(w.title),
      subtitle: Text(_detail(w)),
      onTap: mine == null || open == null ? null : () => open(context, mine),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: run,
    builder: (context, _) {
      final theme = Theme.of(context);
      final last = run.last;
      final job = run.live;
      final running = job != null && job.state == 'running' && job.total > 0;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: GroupCard(
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          context.tr('dates.title'),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      InfoDot(
                        title: context.tr('dates.title'),
                        body: context.tr('dates.info.body'),
                      ),
                    ],
                  ),
                ),
                if (last != null && !run.busy)
                  IconButton(
                    tooltip: context.tr('dates.list.aria'),
                    icon: Icon(
                      run.open ? Ti.chevronUp : Ti.chevronDown,
                      size: IconSizes.standard,
                    ),
                    onPressed: run.toggle,
                  ),
              ],
            ),
            if (run.error.isNotEmpty) ...[
              const SizedBox(height: 8),
              ErrorLine(run.error),
            ],
            if (run.busy) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: running
                    ? (job.done / job.total).clamp(0, 1).toDouble()
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                job?.state == 'queued'
                    ? job!.ahead > 0
                          ? trn('settings.jobs.current.ahead', job.ahead)
                          : context.tr('settings.jobs.current.next')
                    : running
                    ? context.tr('dates.progress', {
                        'done': job.done,
                        'total': job.total,
                      })
                    : context.tr('dates.progress.start'),
                style: theme.textTheme.bodySmall,
              ),
            ] else if (last != null) ...[
              const SizedBox(height: 4),
              Text(
                _summary(context, last.job),
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: run.busy ? null : run.start,
              icon: const Icon(Ti.calendar),
              label: Text(context.tr('dates.start.label')),
            ),
            if (run.open && !run.busy && last != null)
              for (final outcome in _shown.keys) ..._group(context, outcome),
          ],
        ),
      );
    },
  );
}
