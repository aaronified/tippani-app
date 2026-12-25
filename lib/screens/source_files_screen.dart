import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/danger.dart';

import '../api/server_call.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../sources/source_picker.dart';
import '../sources/sources_service.dart';
import '../l10n/l10n.dart';
import 'listen/listen_format.dart' show bytesLabel;
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/large_text.dart';
import '../widgets/row_card.dart';
import '../widgets/sharing_tabs.dart';

/// The source a work's file belongs to: 'book' for a book, 'screen' for a film or a show (a game has none).
String? sourceSubjectOf(Work w) => switch (w.kind) {
  WorkKind.book || WorkKind.other => 'book',
  WorkKind.film || WorkKind.show => 'screen',
  WorkKind.game => null,
};

void _say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Runs [job]; says the server's words when it refuses. True when it worked.
Future<bool> _try(BuildContext context, Future<void> Function() job) async {
  try {
    await job();
    return true;
  } on ServerException catch (e) {
    if (context.mounted) _say(context, e.message);
    return false;
  }
}

/// Source files: the ebooks and subtitle tracks your quotes came from, which give a quote its surroundings. See
/// what is attached (read it again, free the space of an uploaded one, remove one), scan a folder on the server for
/// files that fit your works and attach or turn down what it finds, and attach one by hand from a folder on the
/// server or from this phone.
class SourceFilesScreen extends StatefulWidget {
  const SourceFilesScreen({
    super.key,
    required this.service,
    required this.library,
    required this.picker,
    this.pollEvery = const Duration(seconds: 2),
  });

  final SourcesService service;
  final LibraryStore library;
  final SourcePicker picker;
  final Duration pollEvery;

  @override
  State<SourceFilesScreen> createState() => _SourceFilesScreenState();
}

class _SourceFilesScreenState extends State<SourceFilesScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);
  List<Work> _works = const [];
  List<AttachedSource>? _attached;
  List<SourceMount>? _mounts;
  String _mount = '';
  ScanState _scan = const ScanState();
  List<FoundFile> _found = const [];
  String? _problem;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  /// The work a file is for, with its episode; null when the phone does not hold it.
  String? _workTitle(String subject, int id, [String episode = '']) {
    for (final w in _works) {
      if (w.serverId == id && sourceSubjectOf(w) == subject) {
        return episode.isEmpty ? w.title : '${w.title} · $episode';
      }
    }
    return null;
  }

  /// What is said of a work the phone does not hold.
  String _notHere(String episode) => episode.isEmpty
      ? tx('app.source_files.a_work_not_on_this_phone')
      : tx('app.source_files.a_show_episode', {'episode': episode});

  String _title(String subject, int id, [String episode = '']) =>
      _workTitle(subject, id, episode) ?? _notHere(episode);

  Future<void> _read() async {
    try {
      final works = await widget.library.works();
      final attached = await widget.service.attached();
      final mounts = await widget.service.mounts();
      if (!mounted) return;
      setState(() {
        _works = works;
        _attached = attached;
        _mounts = mounts;
        _problem = null;
        if (_mount.isEmpty || !mounts.any((m) => m.id == _mount)) {
          _mount = mounts.isEmpty ? '' : mounts.first.id;
        }
      });
      await _readFound();
    } on ServerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _readFound() async {
    if (_mount.isEmpty) return;
    try {
      final r = await widget.service.found(_mount);
      if (!mounted) return;
      setState(() {
        _scan = r.scan;
        _found = r.found;
      });
      _timer?.cancel();
      if (r.scan.live) {
        _timer = Timer.periodic(widget.pollEvery, (_) => _poll());
      }
    } on ServerException {
      // the Found tab says nothing until a scan has been asked for
    }
  }

  Future<void> _poll() async {
    if (_busy || _mount.isEmpty) return;
    _busy = true;
    try {
      final s = await widget.service.scanState(_mount);
      if (!mounted) return;
      setState(() => _scan = s);
      if (!s.live) {
        _timer?.cancel();
        await _readFound();
      }
    } on ServerException {
      // keep looking
    } finally {
      _busy = false;
    }
  }

  Future<void> _startScan() async {
    final ok = await _try(context, () async {
      await widget.service.scan(_mount);
    });
    if (ok) await _readFound();
  }

  Future<void> _attachFound(List<FoundFile> files, String bucket) async {
    AttachResult r = const AttachResult();
    final ok = await _try(context, () async {
      r = await widget.service.attachFound(bucket, [
        for (final f in files) f.token,
      ]);
    });
    if (!ok || !mounted) return;
    _say(
      context,
      [
            tx('app.source_files.attached_n', {'n': r.attached}),
            if (r.skipped > 0)
              tx('app.source_files.skipped_n', {'n': r.skipped}),
            if (r.failed > 0)
              tx('app.source_files.unreadable_n', {'n': r.failed}),
          ].join(', ') +
          tx('app.source_files.full_stop'),
    );
    await _read();
  }

  Future<void> _ignoreFound(List<FoundFile> files) async {
    final ok = await _try(
      context,
      () => widget.service.ignoreFound([for (final f in files) f.token]),
    );
    if (ok) await _read();
  }

  Future<void> _remove(AttachedSource s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.source_files.remove_this_file')),
        content: Text(
          context.tr('app.source_files.the_file_is_taken_off_x', {
            'x': _title(s.subject, s.workId, s.episode),
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('common.action.remove.label')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await _try(context, () => widget.service.remove(s.id))) await _read();
  }

  Future<void> _prune(AttachedSource s) async {
    PrunePreview p = const PrunePreview();
    if (!await _try(context, () async {
      p = await widget.service.prunePreview(s.id);
    })) {
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.source_files.free_the_space_of_this_file')),
        content: Text(
          context.tr('app.source_files.the_file_x_is_deleted_from', {
            'x': bytesLabel(p.bytes),
            'x2': bytesLabel(p.keptBytes),
            'keeps': trn('app.source_files.keeps', p.withContext),
            'none': p.withoutContext > 0
                ? ' ${trn('app.source_files.none_to_keep', p.withoutContext)}'
                : '',
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.source_files.free_the_space')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await _try(context, () => widget.service.prune(s.id))) await _read();
  }

  Future<void> _rescan(AttachedSource s) async {
    if (await _try(context, () => widget.service.rescan(s.id)) && mounted) {
      _say(
        context,
        context.tr('app.source_files.read_again_quotes_now_have_the'),
      );
      await _read();
    }
  }

  /// Asks which work a file is for, and (for a show) which episode. Null when cancelled.
  Future<({Work work, String episode})?> _chooseWork() async {
    final candidates = [
      for (final w in _works)
        if (w.serverId != null && sourceSubjectOf(w) != null) w,
    ];
    if (candidates.isEmpty) {
      _say(context, context.tr('app.source_files.none_of_your_works_is_on'));
      return null;
    }
    final work = await showModalBottomSheet<Work>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        var q = '';
        return StatefulBuilder(
          builder: (context, set) {
            final shown = [
              for (final w in candidates)
                if (q.isEmpty ||
                    w.title.toLowerCase().contains(q) ||
                    w.creator.toLowerCase().contains(q))
                  w,
            ];
            return SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.75,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                      context.tr('app.source_files.which_work_is_it_for'),
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      textCapitalization: TextCapitalization.none,
                      decoration: InputDecoration(
                        prefixIcon: Icon(Ti.search),
                        hintText: context.tr(
                          'app.source_files.search_your_works',
                        ),
                        hintMaxLines: hintLines(context),
                      ),
                      onChanged: (v) => set(() => q = v.trim().toLowerCase()),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final w in shown)
                          ListTile(
                            title: Text(w.title),
                            subtitle: w.creator.isEmpty
                                ? null
                                : Text(w.creator),
                            onTap: () => Navigator.pop(context, w),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (work == null || !mounted) return null;
    var episode = '';
    if (work.kind == WorkKind.show) {
      final c = TextEditingController();
      final e = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.tr('common.source.episode.title')),
          content: TextField(
            textCapitalization: TextCapitalization.none,
            controller: c,
            autofocus: true,
            decoration: InputDecoration(
              labelText: context.tr('common.field.episode.label'),
              helperText: context.tr(
                'app.source_files.like_s01e04_a_show_s_subtitles',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('common.action.cancel.label')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, c.text.trim()),
              child: Text(context.tr('common.date.picker.next.aria')),
            ),
          ],
        ),
      );
      if (e == null || e.isEmpty) return null;
      episode = e;
    }
    return (work: work, episode: episode);
  }

  Future<void> _fromPhone() async {
    final SourceFile? file;
    try {
      file = await widget.picker.pick();
    } on SourceTooBig catch (e) {
      if (mounted) _say(context, e.toString());
      return;
    }
    if (file == null || !mounted) return;
    final chosen = await _chooseWork();
    if (chosen == null || !mounted) return;
    final f = file;
    final ok = await _try(
      context,
      () => widget.service.upload(
        bytes: f.bytes,
        fileName: f.name,
        subject: sourceSubjectOf(chosen.work)!,
        workId: chosen.work.serverId!,
        episode: chosen.episode,
      ),
    );
    if (ok && mounted) {
      _say(
        context,
        context.tr('app.source_files.attached_to', {
          'file': f.name,
          'title': chosen.work.title,
        }),
      );
      await _read();
      _tabs.animateTo(0);
    }
  }

  Future<void> _fromFolder() async {
    final mounts = _mounts ?? const [];
    if (mounts.isEmpty) return;
    final picked = await Navigator.of(context)
        .push<({String mount, String rel})>(
          MaterialPageRoute(
            builder: (_) =>
                _BrowseScreen(service: widget.service, mounts: mounts),
          ),
        );
    if (picked == null || !mounted) return;
    final chosen = await _chooseWork();
    if (chosen == null || !mounted) return;
    final ok = await _try(
      context,
      () => widget.service.attachMounted(
        mountId: picked.mount,
        rel: picked.rel,
        subject: sourceSubjectOf(chosen.work)!,
        workId: chosen.work.serverId!,
        episode: chosen.episode,
      ),
    );
    if (ok && mounted) {
      _say(
        context,
        tx('app.source_files.attached_to_title', {'title': chosen.work.title}),
      );
      await _read();
      _tabs.animateTo(0);
    }
  }

  Widget _attachedTab() {
    final list = _attached!;
    final scheme = Theme.of(context).colorScheme;
    if (list.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: EdgeInsets.all(40),
            child: Text(
              context.tr('app.source_files.no_file_is_attached_yet_scan'),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _read,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24, top: 8),
        children: [
          for (final s in list)
            RowCard(
              buttonAtEnd: true,
              child: ListTile(
                leading: Icon(
                  s.state == 'missing' ? Ti.unlink : Ti.fileText,
                  color: s.state == 'missing' ? scheme.error : null,
                ),
                // the headline says which file this is: its work, or where the phone lacks the work, its own name
                title: Text(
                  _workTitle(s.subject, s.workId, s.episode) ?? s.name,
                ),
                subtitle: Text(
                  [
                    if (_workTitle(s.subject, s.workId, s.episode) == null)
                      _notHere(s.episode)
                    else
                      s.name,
                    [
                      s.format.toUpperCase(),
                      if (s.bytes > 0) bytesLabel(s.bytes),
                      if (s.mounted)
                        context.tr('app.source_files.from_a_server_folder')
                      else
                        context.tr('app.source_files.uploaded'),
                      if (s.state == 'pruned')
                        context.tr('app.source_files.space_freed'),
                      if (s.state == 'missing')
                        context.tr('app.source_files.missing_on_the_server'),
                    ].where((x) => x.isNotEmpty).join(' · '),
                    if (s.withContext > 0)
                      context.tr('app.source_files.with_surroundings', {
                        'quotes': countWords('quote', s.withContext),
                      }),
                  ].join('\n'),
                ),
                trailing: PopupMenuButton<String>(
                  icon: const Icon(Ti.dotsVertical),
                  tooltip: context.tr(
                    'settings.appearance.contrast.more.label',
                  ),
                  onSelected: (v) => switch (v) {
                    'rescan' => _rescan(s),
                    'prune' => _prune(s),
                    _ => _remove(s),
                  },
                  itemBuilder: (_) => [
                    if (s.state != 'pruned')
                      PopupMenuItem(
                        value: 'rescan',
                        child: Text(
                          context.tr(
                            'common.shelf.move.reading.again.book.label',
                          ),
                        ),
                      ),
                    if (s.prunable)
                      PopupMenuItem(
                        value: 'prune',
                        child: Text(
                          context.tr('app.source_files.free_the_space'),
                        ),
                      ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(
                        context.tr('app.source_files.remove_the_file'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The folder to look in and the button that looks. With one folder its name stands beside the button. With more,
  /// the choice is the app's own dropdown, the filled box every other choice is; it shares the button's line, and takes
  /// a line of its own where that would leave the folder's name no room (a narrow phone, large text).
  Widget _folderAndScan(List<SourceMount> mounts) {
    final scan = FilledButton.icon(
      onPressed: _scan.live ? null : _startScan,
      icon: const Icon(Ti.search),
      label: Text(
        context.tr(
          _scan.state == 'none'
              ? 'app.source_files.scan'
              : 'app.source_files.scan_again',
        ),
      ),
    );
    Widget beside(Widget folder) => Row(
      children: [
        Expanded(child: folder),
        const SizedBox(width: 12),
        scan,
      ],
    );
    if (mounts.length == 1) {
      return beside(
        Text(
          mounts.first.label,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      );
    }
    final choice = DropdownButtonFormField<String>(
      key: ValueKey(_mount),
      icon: const Icon(Ti.chevronDown),
      isExpanded: true,
      initialValue: _mount,
      items: [
        for (final m in mounts)
          DropdownMenuItem(
            value: m.id,
            child: Text(m.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        setState(() => _mount = v ?? _mount);
        _readFound();
      },
    );
    return LayoutBuilder(
      builder: (context, box) =>
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(320)
          ? beside(choice)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                choice,
                const SizedBox(height: 8),
                Align(alignment: AlignmentDirectional.centerEnd, child: scan),
              ],
            ),
    );
  }

  Widget _foundTab() {
    final mounts = _mounts!;
    if (mounts.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: EdgeInsets.all(40),
            child: Text(
              context.tr('app.source_files.the_server_has_no_folder_to'),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }
    final exact = [
      for (final f in _found)
        if (f.exact) f,
    ];
    final review = [
      for (final f in _found)
        if (!f.exact) f,
    ];
    final text = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _readFound,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: _folderAndScan(mounts),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(switch (_scan.state) {
              'none' => context.tr(
                'app.source_files.not_scanned_yet_a_scan_looks',
              ),
              'queued' => context.tr(
                'app.source_files.waiting_for_the_server_to_start',
              ),
              'running' => tx('app.source_files.looking', {
                'read': countText(_scan.scanned),
                'found': countText(_scan.found),
              }),
              'partial' => tx('app.source_files.stopped_part_way', {
                'read': countText(_scan.scanned),
              }),
              'failed' || 'interrupted' =>
                _scan.error.isEmpty
                    ? tx('app.source_files.the_scan_did_not_finish')
                    : tx('app.source_files.the_scan_did_not_finish_why', {
                        'detail': _scan.error,
                      }),
              _ =>
                _scan.unclaimed > 0
                    ? tx('app.source_files.scan_done_some_unclaimed', {
                        'read': countText(_scan.scanned),
                        'found': countText(_scan.found),
                        'none': countText(_scan.unclaimed),
                      })
                    : tx('app.source_files.scan_done', {
                        'read': countText(_scan.scanned),
                        'found': countText(_scan.found),
                      }),
            }, style: text.bodySmall),
          ),
          if (_scan.live) const LinearProgressIndicator(),
          if (exact.isNotEmpty) ...[
            _FoundHeading(
              context.tr('app.checks_tabs.exact_matches_n', {
                'n': exact.length,
              }),
              action: context.tr('app.source_files.attach_all'),
              onAction: () => _attachFound(exact, 'exact'),
            ),
            for (final f in exact) _foundTile(f),
          ],
          if (review.isNotEmpty) ...[
            _FoundHeading(
              context.tr('app.source_files.to_look_over_n', {
                'n': review.length,
              }),
              action: context.tr('app.source_files.turn_all_down'),
              onAction: () => _ignoreFound(review),
            ),
            for (final f in review) _foundTile(f),
          ],
          if (_found.isEmpty && !_scan.live && _scan.state == 'done')
            Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                context.tr('app.source_files.nothing_new_fits_works_that_have'),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _foundTile(FoundFile f) => RowCard(
    child: Padding(
      // the same room on every side, buttons and words alike
      padding: const EdgeInsets.all(RowCard.inner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            f.episode.isEmpty
                ? f.title
                : context.tr('app.source_files.title_episode', {
                    'title': f.title,
                    'episode': f.episode,
                  }),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Text(
            context.tr(
              f.exact
                  ? tx('app.source_files.found_by_ids')
                  : tx('app.source_files.found_by_name'),
              {'rel': f.rel, 'format': f.format.toUpperCase()},
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () => _ignoreFound([f]),
                  child: Text(context.tr('common.source.found.refuse')),
                ),
                FilledButton.tonal(
                  onPressed: () => _attachFound([f], f.bucket),
                  child: Text(context.tr('common.source.found.attach')),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _addTab() {
    final hasMounts = (_mounts ?? const []).isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SurfaceCard(
          child: ListTile(
            leading: const Icon(Ti.folderOpen),
            title: Text(
              context.tr('app.source_files.from_a_folder_on_the_server'),
            ),
            subtitle: Text(
              hasMounts
                  ? context.tr(
                      'app.source_files.browse_the_server_s_folders_and',
                    )
                  : context.tr(
                      'app.source_files.the_server_has_no_folder_to_2',
                    ),
            ),
            enabled: hasMounts,
            onTap: hasMounts ? _fromFolder : null,
          ),
        ),
        const SizedBox(height: 8),
        SurfaceCard(
          child: ListTile(
            leading: const Icon(Ti.fileUpload),
            title: Text(context.tr('app.source_files.from_this_phone')),
            subtitle: Text(
              context.tr('app.source_files.send_an_ebook_or_a_subtitle'),
            ),
            onTap: _fromPhone,
          ),
        ),
        Padding(
          padding: EdgeInsets.all(16),
          child: Text(context.tr('app.source_files.a_work_has_one_file_a')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final attached = _attached;
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('metadata.section.files.label')),
        bottom: SharingTabs(
          controller: _tabs,
          labels: [
            attached == null
                ? context.tr('app.source_files.attached')
                : context.tr('app.source_files.attached_n_2', {
                    'n': attached.length,
                  }),
            _found.isEmpty
                ? context.tr('app.source_files.found')
                : context.tr('app.source_files.found_n', {'n': _found.length}),
            context.tr('common.action.add.label'),
          ],
        ),
      ),
      body: UnderTheBar.padded(
        child: _problem != null && attached == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_problem!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _read,
                        child: Text(context.tr('common.source.retry')),
                      ),
                    ],
                  ),
                ),
              )
            : attached == null || _mounts == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabs,
                children: [_attachedTab(), _foundTab(), _addTab()],
              ),
      ),
    );
  }
}

class _FoundHeading extends StatelessWidget {
  const _FoundHeading(
    this.text, {
    required this.action,
    required this.onAction,
  });

  final String text, action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(RowCard.textEdge, 16, 16, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}

/// Walks a folder of the server's library to choose a file. Pops `(mount, rel)`.
class _BrowseScreen extends StatefulWidget {
  const _BrowseScreen({required this.service, required this.mounts});

  final SourcesService service;
  final List<SourceMount> mounts;

  @override
  State<_BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<_BrowseScreen> {
  late String _mount = widget.mounts.first.id;
  FolderListing? _list;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _open('');
  }

  Future<void> _open(String path) async {
    setState(() => _problem = null);
    try {
      final l = await widget.service.browse(_mount, path);
      if (mounted) setState(() => _list = l);
    } on ServerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _list;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(
          l == null || l.root ? context.tr('app.checks.choose_a_file') : l.path,
        ),
        leading: BackButton(
          onPressed: () {
            if (l != null && !l.root) {
              _open(l.parent);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        actions: [
          if (widget.mounts.length > 1)
            PopupMenuButton<String>(
              tooltip: context.tr('app.source_files.folder'),
              icon: const Icon(Ti.folderStar),
              onSelected: (v) {
                setState(() => _mount = v);
                _open('');
              },
              itemBuilder: (_) => [
                for (final m in widget.mounts)
                  PopupMenuItem(value: m.id, child: Text(m.label)),
              ],
            ),
        ],
      ),
      body: UnderTheBar(
        builder: (context) => _problem != null
            ? Center(child: Text(_problem!))
            : l == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: PageHead.under(context),
                children: [
                  if (l.entries.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(40),
                      child: Text(
                        context.tr(
                          'app.source_files.nothing_here_an_ebook_or_subtitle',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final e in l.entries)
                    ListTile(
                      leading: Icon(e.dir ? Ti.folder : Ti.fileText),
                      title: Text(e.name),
                      subtitle: e.dir || e.size == 0
                          ? null
                          : Text(bytesLabel(e.size)),
                      onTap: () => e.dir
                          ? _open(e.rel)
                          : Navigator.pop(context, (mount: _mount, rel: e.rel)),
                    ),
                  if (l.truncated)
                    Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        context.tr(
                          'app.source_files.only_the_first_part_of_this',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
