import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/message_bar.dart';
import '../admin/admin_service.dart';
import 'admin_widgets.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../people/choices.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import '../theme/success.dart';
import '../text/human_date.dart';
import 'library_widgets.dart' show EmptyState;
import '../widgets/problem_note.dart';

/// What a kind of job is called, in words. A kind the app has no words for is shown as "Job".
String jobKindName(String kind) =>
    {
      'fill': tx('app.admin_jobs.fill_in_missing_details'),
      'covers': tx('settings.jobs.kind.covers'),
      'people': tx('app.admin_jobs.fetch_portraits_and_details'),
      'reverify': tx('app.admin_jobs.re_check_details'),
      'reverify-apply': tx('app.admin_jobs.apply_a_re_check'),
      'backup': tx('app.admin_backup.back_up_the_server'),
      'backup.safety': tx('app.admin_jobs.safety_copy_before_a_restore'),
      'import': tx('app.checks.import_a_file'),
      'import.approve': tx('settings.jobs.kind.import-approve'),
      'library.scan': tx('app.admin_jobs.scan_the_library_folders'),
      'abs.sync': tx('settings.jobs.kind.abs-sync'),
      'grimmory.sync': tx('settings.jobs.kind.grimmory-sync'),
      'models.fetch': tx('settings.jobs.kind.models-fetch'),
      'dates': tx('settings.jobs.kind.dates'),
      'signin.oidc': tx('settings.jobs.kind.signin-oidc'),
      'request': tx('settings.jobs.kind.request'),
      'lookup.book': tx('app.admin_jobs.look_up_a_book'),
      'lookup.movie': tx('app.admin_jobs.look_up_a_film'),
      'lookup.images': tx('app.admin_jobs.look_up_pictures'),
      'lookup.portrait': tx('app.admin_jobs.fetch_a_portrait'),
      'lookup.links': tx('app.admin_jobs.look_up_links'),
      'lookup.person': tx('app.admin_jobs.look_up_a_person'),
      'lookup.reverify': tx('app.admin_jobs.re_check_one_work'),
      'lookup.cast-image': tx('app.admin_jobs.fetch_a_cast_picture'),
      'lookup.cast-imdb': tx('app.admin_jobs.fetch_a_cast_list'),
      'lookup.cast-tvdb': tx('app.admin_jobs.fetch_a_cast_list'),
      'lookup.cast-art': tx('app.admin_jobs.fetch_cast_art'),
      'lookup.signature': tx('app.admin_jobs.fetch_a_signature'),
      'update.check': tx('app.admin_jobs.check_for_an_update'),
      'update.apply': tx('app.admin_jobs.update_the_server'),
      'metadata.test': tx('app.admin_jobs.test_the_metadata_sources'),
      'notify.test': tx('app.admin_jobs.send_a_test_note'),
      'work.save': tx('settings.jobs.kind.work-save'),
      'person.save': tx('settings.jobs.kind.person-save'),
      'character.save': tx('app.admin_jobs.save_a_character'),
      'restore': tx('app.admin_jobs.restore_a_backup'),
      'reset': tx('app.admin_jobs.reset_the_library'),
      'notify.daily': tx('app.admin_jobs.daily_note'),
    }[kind] ??
    tx('settings.jobs.kind.other');

/// What the common-job rows are called.
String commonJobName(String id) =>
    {
      'fill-all': tx('app.admin_jobs.fill_in_every_work'),
      'people-missing': tx(
        'app.admin_jobs.fetch_missing_portraits_and_details',
      ),
      'covers': tx('app.admin_jobs.fetch_every_cover'),
      'backup': tx('app.admin_backup.back_up_the_server'),
    }[id] ??
    jobKindName(id);

/// The counts a finished job reports that the app has words for; any other is written as the server names it.
const _counted = {
  'staged',
  'added',
  'scanned',
  'found',
  'fields',
  'filled',
  'disagree',
  'none',
  'unlinked',
  'kept',
  'fetched',
  'enriched',
  'ok',
  'items',
  'changes',
  'applied',
  'unpinned',
  'skipped',
  'failed',
};

/// "300 added", "40 skipped". People left for the reader to tell apart are said as that (ADR-0164).
String _countLine(String key, int value) => key == 'choose'
    ? trn('app.choices.need', value)
    : _counted.contains(key)
    ? trn('settings.jobs.count.$key', value)
    : tx('app.admin_jobs.value_key', {'value': value, 'key': key});

String _stateName(String s) => switch (s) {
  'queued' => tx('settings.jobs.state.queued'),
  'running' => tx('settings.jobs.state.running'),
  'succeeded' => tx('common.action.done.label'),
  'failed' => tx('settings.jobs.state.failed'),
  'stopped' => tx('settings.jobs.state.stopped'),
  'interrupted' => tx('settings.jobs.state.interrupted'),
  // a state the app has no word for is still written as the others are, with a capital
  _ => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}',
};

/// The server's jobs: what is running and waiting now (read again every few seconds while you look), what ran in
/// the last thirty days, and the common jobs you can start. Each can be stopped while it is alive and run again
/// after it ends, and its log can be read.
class AdminJobsScreen extends StatefulWidget {
  const AdminJobsScreen({
    super.key,
    required this.service,
    this.pollEvery = const Duration(seconds: 3),
    this.ownOnly = false,
  });

  final AdminService service;

  /// A reader who is not an administrator: the server shows and stops only their own jobs, and the words say so.
  final bool ownOnly;
  final Duration pollEvery;

  @override
  State<AdminJobsScreen> createState() => _AdminJobsScreenState();
}

class _AdminJobsScreenState extends State<AdminJobsScreen> {
  JobsPage? _current, _past;
  List<CommonJob>? _common;
  String? _problem;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _read();
    _timer = Timer.periodic(widget.pollEvery, (_) => _read(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _read({bool quiet = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      final cur = await widget.service.jobs(view: 'current');
      final past = await widget.service.jobs(view: 'past');
      final common = await widget.service.commonJobs();
      if (mounted) {
        setState(() {
          _current = cur;
          _past = past;
          _common = common;
          _problem = null;
        });
      }
    } on Object catch (e) {
      if (mounted && !quiet) setState(() => _problem = '$e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _stop(JobInfo j) async {
    if (await attempt(context, () => widget.service.stopJob(j.id))) _read();
  }

  Future<void> _rerun(JobInfo j) async {
    if (await attempt(context, () async => widget.service.rerun(j.id))) {
      _read();
    }
  }

  Future<void> _start(CommonJob j) async {
    if (await attempt(
      context,
      () async => widget.service.startJob(j.kind, j.params),
    )) {
      _read();
    }
  }

  Future<void> _stopAll() async {
    final ok = await confirmDialog(
      context,
      title: context.tr(
        widget.ownOnly
            ? 'app.admin_jobs.stop_your_jobs'
            : 'app.admin_jobs.stop_every_job',
      ),
      body: context.tr(
        widget.ownOnly
            ? 'app.admin_jobs.your_running_job_and_every_waiting'
            : 'app.admin_jobs.the_running_job_and_every_waiting',
      ),
      yes: context.tr('settings.jobs.current.stop-all.label'),
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await attempt(context, widget.service.stopAll)) _read();
  }

  Future<void> _log(JobInfo j) async {
    List<String> lines;
    try {
      lines = await widget.service.jobLog(j.id);
    } on Object catch (e) {
      if (mounted) say(context, '$e');
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              '${jobKindName(j.kind)}${j.subject.isEmpty ? '' : ' · ${j.subject}'}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (lines.isEmpty)
              Text(context.tr('app.admin_jobs.this_job_logged_nothing')),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: SelectableText(
                  l,
                  style: const TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A state's own colours, so what failed, what finished and what waits do not look alike. The theme's containers
  /// are all one pink under a red accent: failed is the danger red itself, done the app's green, stopped a plain grey.
  (Color, Color) _tone(String state) {
    final scheme = Theme.of(context).colorScheme;
    final done = successScheme(context);
    return switch (state) {
      'failed' || 'interrupted' => (scheme.error, scheme.onError),
      'running' => (scheme.primary, scheme.onPrimary),
      'queued' => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      'succeeded' => (done.primaryContainer, done.onPrimaryContainer),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
  }

  Widget _card(JobInfo j) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (tone, onTone) = _tone(j.state);
    final counts = j.counts.entries.where((e) => e.value > 0).toList();
    final name = jobKindName(j.kind);
    // a kind the app has no words for is "Job"; the server's own name for it says which one
    final subject = j.subject.isEmpty && name == tx('settings.jobs.kind.other')
        ? j.kind
        : j.subject;
    final actions = j.live || j.rerunnable;
    // a button's words end where the state's badge does: the card leaves 4 at that side and the button 12
    final buttonStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 12),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfaceCard(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _log(j),
          child: Padding(
            // the buttons bring their own room below them
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              16,
              4,
              actions ? 4 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    // one step between any two lines of a card
                    spacing: 8,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(name, style: text.titleSmall)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tone,
                              borderRadius: BorderRadius.circular(99),
                              // the grey one is near the card's own colour, so it is edged
                              border: tone == scheme.surfaceContainerHighest
                                  ? Border.all(color: scheme.outlineVariant)
                                  : null,
                            ),
                            child: Text(
                              _stateName(j.state),
                              style: text.labelSmall?.copyWith(color: onTone),
                            ),
                          ),
                        ],
                      ),
                      if (subject.isNotEmpty)
                        Text(
                          subject,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (j.live && j.total > 0) ...[
                        LinearProgressIndicator(
                          value: (j.done / j.total).clamp(0, 1).toDouble(),
                        ),
                        Text(
                          context.tr('quiz.progress.label', {
                            'done': j.done,
                            'total': j.total,
                          }),
                          style: text.labelSmall,
                        ),
                      ],
                      if (j.state == 'queued' && j.ahead > 0)
                        Text(
                          context.tr('app.admin_jobs.ahead_ahead_of_it', {
                            'ahead': j.ahead,
                          }),
                          style: text.labelSmall,
                        ),
                      if (j.error.isNotEmpty)
                        ErrorLine(j.error, style: text.bodySmall),
                      if (counts.isNotEmpty && !j.live)
                        Wrap(
                          spacing: 12,
                          children: [
                            for (final e in counts)
                              Text(
                                _countLine(e.key, e.value),
                                style: text.labelSmall,
                              ),
                          ],
                        ),
                      // names several people share wait in Checks
                      if (!j.live && (j.counts['choose'] ?? 0) > 0)
                        if (PeopleChoicesScope.listOf(context) case final open?)
                          TextButton(
                            onPressed: () => open(context),
                            child: Text(context.tr('people.choice.go')),
                          ),
                      if (j.username.isNotEmpty)
                        Text(
                          context.tr('app.admin_jobs.by_username', {
                            'username': j.username,
                          }),
                          style: text.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (actions)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(
                      spacing: 8,
                      children: [
                        if (j.live)
                          TextButton.icon(
                            style: buttonStyle,
                            onPressed: () => _stop(j),
                            icon: const Icon(Ti.playerStopFilled),
                            label: Text(
                              context.tr('settings.jobs.current.stop.label'),
                            ),
                          ),
                        if (j.rerunnable)
                          TextButton.icon(
                            style: buttonStyle,
                            onPressed: () => _rerun(j),
                            icon: const Icon(Ti.rotate),
                            label: Text(
                              context.tr('settings.jobs.past.rerun.label'),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _commonCard(CommonJob j) {
    final scheme = Theme.of(context).colorScheme;
    final last = j.last;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfaceCard(
        child: ListTile(
          title: Text(commonJobName(j.id)),
          subtitle: Text(
            j.current != null
                ? context.tr('app.admin_jobs.state_now', {
                    'state': _stateName(j.current!.state),
                  })
                : last == null
                ? context.tr('app.admin_jobs.not_run_in_the_last_thirty')
                : last.finishedAt == null
                ? context.tr('app.admin_jobs.last_state', {
                    'state': _stateName(last.state),
                  })
                : context.tr('app.admin_jobs.last_state_on', {
                    'state': _stateName(last.state),
                    'day': humanDay(last.finishedAt!.toLocal()),
                  }),
          ),
          trailing: j.current != null
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : FilledButton.tonal(
                  onPressed: () => _start(j),
                  child: Text(context.tr('settings.jobs.common.run.label')),
                ),
          iconColor: scheme.primary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current, past = _past, common = _common;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: ShellAppBar(
          title: Text(context.tr('settings.section.jobs.label')),
          actions: [
            if (cur != null && cur.jobs.isNotEmpty)
              // only on the Now tab: the others have nothing for it to stop
              Builder(
                builder: (context) {
                  final tabs = DefaultTabController.of(context);
                  return ListenableBuilder(
                    listenable: tabs,
                    // Stopping every job is the screen's one weighty press, so it says what it does in words rather
                    // than as a bare square (F-049).
                    builder: (context, _) => tabs.index != 0
                        ? const SizedBox.shrink()
                        : TextButton.icon(
                            style: dangerTextStyle(context),
                            icon: const Icon(Ti.playerStopFilled),
                            label: Text(
                              context.tr(
                                widget.ownOnly
                                    ? 'app.admin_jobs.stop_your_jobs_2'
                                    : 'app.admin_jobs.stop_every_job_2',
                              ),
                            ),
                            onPressed: _stopAll,
                          ),
                  );
                },
              ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(
                text: cur == null || cur.jobs.isEmpty
                    ? tx('locators.now')
                    : tx('app.admin_jobs.now_n', {'n': cur.jobs.length}),
              ),
              Tab(text: context.tr('app.admin_jobs.past')),
              Tab(text: context.tr('app.admin_jobs.common')),
            ],
          ),
        ),
        body: AboveTheMessage(
          child: _problem != null && cur == null
              ? ProblemState(
                  cause: _problem!,
                  onRetry: _read,
                  retryLabel: context.tr('common.source.retry'),
                )
              : cur == null || past == null || common == null
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  children: [
                    _list(
                      cur.jobs,
                      context.tr('settings.jobs.current.empty'),
                      () => _read(),
                    ),
                    _list(
                      past.jobs,
                      context.tr('app.admin_jobs.no_job_has_ended_in_the'),
                      () => _read(),
                    ),
                    RefreshIndicator(
                      onRefresh: () => _read(),
                      child: common.isEmpty
                          ? _nothing(
                              context.tr(
                                'app.admin_jobs.this_server_has_no_queue_so',
                              ),
                            )
                          : ListView(
                              padding: const EdgeInsets.only(
                                top: 8,
                                bottom: 24,
                              ),
                              children: [
                                for (final j in common) _commonCard(j),
                              ],
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// The app's empty state, filling the tab, which can still be pulled to read again.
  Widget _nothing(String title) => LayoutBuilder(
    builder: (context, box) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: box.maxHeight,
          child: EmptyState(icon: Ti.history, title: title),
        ),
      ],
    ),
  );

  Widget _list(
    List<JobInfo> jobs,
    String empty,
    Future<void> Function() refresh,
  ) {
    return RefreshIndicator(
      onRefresh: refresh,
      child: jobs.isEmpty
          ? _nothing(empty)
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [for (final j in jobs) _card(j)],
            ),
    );
  }
}
