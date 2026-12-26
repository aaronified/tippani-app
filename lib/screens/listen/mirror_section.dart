import 'package:flutter/material.dart';

import '../../theme/danger.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/listen_kit.dart';
import '../../listen/mirror/edition_store.dart';
import '../../listen/mirror/mirror_controller.dart';
import '../../listen/abs/abs_problem.dart';
import '../../widgets/outcome.dart';

/// "Mirror into your library" on the Audiobookshelf page: tick the libraries, see what a run will do, run it
/// again, take the last run back. Nothing is mirrored until a library is ticked.
class MirrorSection extends StatefulWidget {
  const MirrorSection({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<MirrorSection> createState() => _MirrorSectionState();
}

class _MirrorSectionState extends State<MirrorSection> {
  List<AbsLibrary> _libraries = const [];
  Map<String, int> _counts = const {};
  Object? _error;
  MirrorBatch? _batch;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.kit.mirror!.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    widget.kit.mirror?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) _refreshBatch();
  }

  Future<void> _refreshBatch() async {
    final b = await widget.kit.mirror!.lastBatch();
    if (mounted) setState(() => _batch = b);
  }

  Future<void> _load() async {
    final c = widget.kit.abs.client();
    if (c == null) return;
    try {
      final libs = [
        for (final l in await c.libraries())
          if (l.isBooks) l,
      ];
      final counts = <String, int>{};
      for (final l in libs) {
        counts[l.id] = (await c.books(l.id, limit: 1)).total;
      }
      final b = await widget.kit.mirror!.lastBatch();
      if (!mounted) return;
      setState(() {
        _libraries = libs;
        _counts = counts;
        _batch = b;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    } finally {
      c.close();
    }
  }

  /// Why the last cover or details did not come, in words.
  String _whyNot(MirrorController m) => switch (m.fetchError) {
    null => context.tr('app.outcome.no_cover'),
    final AbsException e => context.tr(absProblemToken(e)),
    _ => context.tr('app.outcome.unknown'),
  };

  /// A run the reader asked for, and then how it went.
  Future<void> _run(MirrorController m) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await m.run() || !mounted) return;
    final e = m.error;
    sayOutcome(
      messenger,
      syncedWords(why: e == null ? null : context.tr(absProblemToken(e))),
    );
  }

  Future<void> _fetch(MirrorController m) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await m.fetchMetadata() || !mounted) return;
    final e = m.error;
    final missed = m.fetchFailed > 0
        ? trn('app.outcome.unfetched', m.fetchFailed)
        : '';
    sayOutcome(
      messenger,
      e != null
          ? notFetchedWords(context.tr(absProblemToken(e)))
          : m.fetched == 0 && m.fetchFailed > 0
          ? notFetchedWords(_whyNot(m))
          : fetchedWords([
              if (m.fetched > 0) trn('app.outcome.books', m.fetched),
            ]),
      notes: [if (e == null && m.fetched > 0) missed],
    );
  }

  Future<void> _undo() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.mirror_undo')),
        content: Text(context.tr('app.listen.mirror_undo_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.listen.mirror_undo')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final left = await widget.kit.mirror!.undoLast();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      // over the message of the run being undone, not queued behind it
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            left.isEmpty
                ? context.tr('app.listen.mirror_undone')
                : context.tr('app.listen.mirror_undone_left', {
                    'n': left.length,
                  }),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.kit.mirror!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final total = [for (final id in m.chosen) _counts[id] ?? 0]
            .fold<int>(0, (a, b) => a + b);
        final r = m.lastReport;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Text(
              context.tr('app.listen.mirror_title'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(context.tr('app.listen.mirror_note')),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.tr(absProblemToken(_error!)),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            for (final l in _libraries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.name),
                subtitle: Text(countWords('book', _counts[l.id] ?? 0)),
                value: m.chosen.contains(l.id),
                onChanged: m.running
                    ? null
                    : (on) async {
                        await m.choose(l.id, on ?? false);
                        if (mounted) await _run(m);
                      },
              ),
            if (m.chosen.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  context.tr('app.listen.mirror_preview', {
                    'n': total,
                    'libraries': m.chosen.length,
                  }),
                ),
              ),
            if (m.running)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('app.listen.mirror_running', {'n': m.seen}),
                    ),
                    const SizedBox(height: 4),
                    const LinearProgressIndicator(),
                  ],
                ),
              ),
            if (r != null && !m.running)
              Text(
                context.tr('app.listen.mirror_report', {
                  'created': r.created,
                  'linked': r.linked,
                  'missing': r.missing,
                }),
              ),
            if (r != null && r.possibleDuplicates.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.tr('app.listen.mirror_duplicates', {
                    'n': r.possibleDuplicates.length,
                  }),
                ),
              ),
            if (m.filling)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.tr('app.listen.fetching_metadata', {'n': m.toFetch}),
                ),
              )
            else if (m.fetchFailed > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.tr('app.listen.fetch_failed', {
                    'n': m.fetchFailed,
                    'why': _whyNot(m),
                  }),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (m.chosen.isNotEmpty)
                  OutlinedButton(
                    onPressed: m.running ? null : () => _run(m),
                    child: Text(context.tr('app.listen.mirror_refresh')),
                  ),
                OutlinedButton(
                  key: const ValueKey('fetch-metadata'),
                  onPressed: m.running || m.filling ? null : () => _fetch(m),
                  child: Text(context.tr('app.listen.fetch_metadata')),
                ),
                if (_batch != null && !m.running)
                  OutlinedButton(
                    onPressed: _undo,
                    child: Text(context.tr('app.listen.mirror_undo')),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
