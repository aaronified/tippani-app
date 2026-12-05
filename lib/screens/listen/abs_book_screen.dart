import 'package:flutter/material.dart';

import '../admin_widgets.dart' show confirmDialog;
import '../../library/models.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../theme/material_surface.dart';
import '../../theme/danger.dart';
import '../../theme/tabler.dart';
import 'abs_browse_screen.dart' show AbsProblem;
import 'abs_cover.dart';
import 'download_actions.dart';
import 'listen_format.dart';
import 'player_screen.dart';
import 'progress_actions.dart';

/// One audiobook: its cover and details, Play or Resume, the chapters and the bookmarks. A chapter or a
/// bookmark starts the book from there.
class AbsBookScreen extends StatefulWidget {
  const AbsBookScreen({
    super.key,
    required this.kit,
    required this.itemId,
    this.known,
  });

  final ListenKit kit;
  final String itemId;

  /// What the list already knew, shown while the rest loads.
  final AbsBook? known;

  @override
  State<AbsBookScreen> createState() => _AbsBookScreenState();
}

class _AbsBookScreenState extends State<AbsBookScreen> {
  AbsClient? _client;
  AbsBookDetail? _detail;
  List<AbsBookmark> _bookmarks = const [];
  Object? _error;
  bool _loading = true;
  bool _wholeDescription = false;
  bool _canDownload = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final c = widget.kit.abs.client();
    if (c == null) {
      setState(() {
        _loading = false;
        _error = const AbsException(AbsFailure.unauthorised);
      });
      return;
    }
    _client?.close();
    _client = c;
    try {
      final d = await c.book(widget.itemId);
      final me = await c.me();
      final mirror = widget.kit.mirror;
      final edition = await mirror?.sharedEdition(widget.itemId);
      final shared = edition == null ? null : await mirror!.workOf(edition);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _bookmarks = [
          for (final b in me.bookmarks)
            if (b.itemId == widget.itemId) b,
        ]..sort((a, b) => a.time.compareTo(b.time));
        _canDownload = me.canDownload;
        _sharedWork = shared;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  /// The work this audiobook shares (matched by title or linked by hand), when it is not simply the book's own.
  Work? _sharedWork;

  AbsBook? get _book => _detail?.book ?? widget.known;

  Future<void> _unlink(AbsBook b) async {
    final work = _sharedWork;
    if (work == null) return;
    final sure = await confirmDialog(
      context,
      title: context.tr('app.listen.unlink_title'),
      body: context.tr('app.listen.unlink_body', {'title': work.title}),
      yes: context.tr('app.listen.unlink_yes'),
      danger: true,
    );
    if (!sure || !mounted) return;
    await widget.kit.mirror!.unlink(b);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.tr('app.listen.unlink_done'))),
      );
    await _load();
  }

  Future<void> _play({double? from}) async {
    final b = _book;
    final c = _client;
    if (b == null || c == null) return;
    final loaded = widget.kit.player.state?.itemId == b.id;
    if (!loaded || from != null) {
      await widget.kit.player.play(
        itemId: b.id,
        title: b.title,
        author: b.author,
        coverUrl: c.coverUri(b.id, width: 600, stamp: b.updatedAt).toString(),
        startSeconds: from,
      );
    } else if (!widget.kit.player.playing) {
      await widget.kit.player.resume();
    }
    if (!mounted) return;
    await openPlayer(context, widget.kit);
  }

  @override
  Widget build(BuildContext context) {
    final b = _book;
    final c = _client;
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(b?.title ?? ''),
        actions: [
          if (b != null &&
              c != null &&
              (_detail?.progress != null || _sharedWork != null))
            PopupMenuButton<Object>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('app.listen.player_settings'),
              onSelected: (a) async {
                if (a is! ProgressAction) {
                  await _unlink(b);
                  return;
                }
                final done = await runProgressAction(
                  context,
                  widget.kit,
                  c,
                  b.id,
                  a,
                );
                if (done) await _load();
              },
              itemBuilder: (_) => [
                if (_detail?.progress != null) ...[
                  PopupMenuItem<Object>(
                    value: ProgressAction.removeFromContinue,
                    child: Text(context.tr('app.listen.remove_from_continue')),
                  ),
                  PopupMenuItem<Object>(
                    value: ProgressAction.reset,
                    child: Text(context.tr('app.listen.reset_progress')),
                  ),
                ],
                if (_sharedWork != null)
                  PopupMenuItem<Object>(
                    value: 'unlink',
                    child: Text(
                      context.tr('app.listen.unlink_menu', {
                        'title': _sharedWork!.title,
                      }),
                      style: TextStyle(color: dangerColor(context)),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: _error != null && b == null
          ? AbsProblem(error: _error!, onRetry: _load)
          : b == null || c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Center(
                  child: AbsCover(
                    uri: c.coverUri(b.id, width: 600, stamp: b.updatedAt),
                    size: 220,
                    radius: 12,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  b.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                if (b.subtitle.isNotEmpty)
                  Text(
                    b.subtitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                if (b.author.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      b.author,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                const SizedBox(height: 12),
                _facts(context, b),
                const SizedBox(height: 16),
                ListenableBuilder(
                  listenable: widget.kit.player,
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _playButton(context, b),
                      ..._elsewhere(context, b),
                    ],
                  ),
                ),
                if (_canDownload) ...[
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: widget.kit.player,
                    builder: (context, _) => _downloadButton(context, b),
                  ),
                ],
                if (_loading) ...[
                  const SizedBox(height: 24),
                  const Center(child: CircularProgressIndicator()),
                ],
                if (_error != null && _detail == null) ...[
                  const SizedBox(height: 16),
                  AbsProblem(error: _error!, onRetry: _load),
                ],
                if (_detail != null) ..._more(context, _detail!),
              ],
            ),
    );
  }

  Widget _facts(BuildContext context, AbsBook b) {
    final len = hoursMinutes(b.duration);
    final rows = <(String, String)>[
      if (b.narrator.isNotEmpty)
        (context.tr('app.listen.narrated_by'), b.narrator),
      if (b.series.isNotEmpty) (context.tr('app.listen.series'), b.series),
      if (b.year.isNotEmpty) (context.tr('app.listen.published'), b.year),
      if (b.duration > 0)
        (
          context.tr('app.listen.duration'),
          context.tr('app.listen.length', {
            'hours': len.hours,
            'minutes': len.minutes,
          }),
        ),
    ];
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    r.$1,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(child: Text(r.$2)),
              ],
            ),
          ),
      ],
    );
  }

  /// How far ahead the server's place must be before it is offered, so a few seconds of drift says nothing.
  static const _elsewhereGap = 30.0;

  /// The book is loaded here and paused, and the server holds a place well ahead of it (listened to on another
  /// device): offer a jump. Only ever ahead, because the phone may hold listening it has not sent yet. It never
  /// moves by itself, and a playing book is never interrupted.
  List<Widget> _elsewhere(BuildContext context, AbsBook b) {
    final s = widget.kit.player.state;
    final p = _detail?.progress;
    if (s == null || s.itemId != b.id || s.playing || p == null || p.finished) {
      return const [];
    }
    if (p.currentTime < widget.kit.player.position + _elsewhereGap) {
      return const [];
    }
    return [
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('jump-elsewhere'),
        onPressed: () => widget.kit.player.seek(p.currentTime),
        icon: const Icon(Ti.deviceMobile),
        label: Text(
          context.tr('app.listen.jump_elsewhere', {
            'time': clock(p.currentTime),
          }),
        ),
      ),
    ];
  }

  Widget _playButton(BuildContext context, AbsBook b) {
    final s = widget.kit.player.state;
    final here = s != null && s.itemId == b.id;
    final p = _detail?.progress;
    final started = (p?.currentTime ?? 0) > 5;
    final finished = p?.finished ?? false;
    final label = here
        ? (s.playing
              ? context.tr('app.listen.open_player')
              : context.tr('app.listen.resume'))
        : finished
        ? context.tr('app.listen.play_again')
        : started
        ? context.tr('app.listen.resume_at', {'time': clock(p!.currentTime)})
        : context.tr('app.listen.play');
    return FilledButton.icon(
      onPressed: () => _play(from: finished && !here ? 0 : null),
      icon: Icon(here && s.playing ? Ti.activity : Ti.playerPlayFilled),
      label: Text(label),
    );
  }

  Widget _downloadButton(BuildContext context, AbsBook b) {
    final player = widget.kit.player;
    final d = player.downloadOf(b.id);
    if (d == null || d.stage == DownloadStage.failed) {
      return OutlinedButton.icon(
        onPressed: () => player.download(b.id),
        icon: const Icon(Ti.download),
        label: Text(
          d?.problem == null
              ? context.tr('app.listen.download')
              : context.tr('app.listen.download_again'),
        ),
      );
    }
    if (d.isDone) {
      return OutlinedButton.icon(
        style: dangerOutlinedStyle(context),
        onPressed: () => deleteDownloadAsking(context, widget.kit, d),
        icon: const Icon(Ti.circleCheck),
        label: Text(
          context.tr('app.listen.downloaded_remove', {
            'size': bytesLabel(d.bytesTotal),
          }),
        ),
      );
    }
    return OutlinedButton.icon(
      style: dangerOutlinedStyle(context),
      onPressed: () => stopDownloadAsking(context, widget.kit, d),
      icon: const Icon(Ti.x),
      label: Text(
        context.tr('app.listen.dl_progress_cancel', {
          'percent': (d.fraction * 100).round(),
        }),
      ),
    );
  }

  List<Widget> _more(BuildContext context, AbsBookDetail d) {
    final scheme = Theme.of(context).colorScheme;
    return [
      if (d.description.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text(
          context.tr('app.listen.about'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () => setState(() => _wholeDescription = !_wholeDescription),
          child: Text(
            _stripTags(d.description),
            maxLines: _wholeDescription ? null : 5,
            overflow: _wholeDescription ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
      if (_bookmarks.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text(
          context.tr('app.listen.your_bookmarks'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final m in _bookmarks)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Ti.bookmark, color: scheme.primary),
            title: Text(m.title),
            trailing: Text(clock(m.time.toDouble())),
            onTap: () => _play(from: m.time.toDouble()),
          ),
      ],
      if (d.chapters.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text(
          context.tr('app.listen.chapters_count', {'n': d.chapters.length}),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final ch in d.chapters)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(ch.title),
            subtitle: Text(
              context.tr('app.listen.chapter_start_length', {
                'start': clock(ch.start),
                'length': clock(ch.end - ch.start),
              }),
            ),
            onTap: () => _play(from: ch.start),
          ),
      ],
    ];
  }

  /// ABS descriptions can carry HTML; the words are what is shown.
  static String _stripTags(String html) => html
      .replaceAll(RegExp(r'<br\s*/?>|</p>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
