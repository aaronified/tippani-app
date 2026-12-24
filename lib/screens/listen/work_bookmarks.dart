import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import '../../listen/player/bookmark_clip.dart';
import '../../theme/material_surface.dart' show SurfaceCard;
import '../../theme/tabler.dart';
import 'bookmark_portion_screen.dart';
import 'bookmarks_screen.dart' show bookmarkErrorToken;
import 'listen_format.dart';

/// The clips of a work's audiobooks that are not yet quotes, drawn as the same card as the pending imports above the
/// quotes, and only when there is one to add (ADR-0113). Two rows show; the rest are behind "N more". Each row
/// says when in the book it was pressed, the chapter, its first words (or that it is waiting for them) and whether
/// they are ready; pressing one opens the tuning screen, whose Add to annotations puts the quote on this page. A row
/// still waiting opens too, so its words can be typed (ADR-0055).
///
/// Opening the page also puts words to the waiting clips (the native side refuses below 15% battery and while a
/// book plays, and says which), because a clip cannot be added before it has words.
class WorkBookmarks extends StatefulWidget {
  const WorkBookmarks({super.key, required this.workId, this.onAdded});

  final int workId;

  /// Called when the tuning screen added a quote, so the page can read its quotes again.
  final VoidCallback? onAdded;

  @override
  State<WorkBookmarks> createState() => _WorkBookmarksState();
}

class _WorkBookmarksState extends State<WorkBookmarks> {
  Set<String> _items = const {};
  bool _asked = false;
  bool _working = false;
  bool _all = false;
  String? _refused;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final scope = ListenScope.of(context);
    if (scope?.kit == null || scope?.editions == null) return;
    // the kit and the editions are the app's; the page reads them once as it opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open(scope!.kit!, scope.editions!);
    });
  }

  Future<void> _open(ListenKit kit, EditionStore editions) async {
    final mine = await editions.editionsOf(widget.workId);
    if (!mounted) return;
    setState(() {
      _items = {
        for (final e in mine)
          if (e.type == EditionType.audio && e.sourceId == 'abs') e.remoteId,
      };
    });
    if (_items.isEmpty) return;
    await kit.player.refreshBookmarks();
    if (!mounted) return;
    await _putWords(kit);
  }

  List<BookmarkClip> _clips(ListenKit kit) => [
    for (final b in kit.player.bookmarks)
      if (_items.contains(b.itemId) &&
          b.stage != BookmarkStage.queued &&
          b.stage != BookmarkStage.titled)
        b,
  ];

  Future<void> _putWords(ListenKit kit) async {
    if (_working || !_clips(kit).any((b) => b.waitingForWords)) return;
    setState(() {
      _working = true;
      _refused = null;
    });
    try {
      final r = await kit.player.transcribePending();
      if (mounted) setState(() => _refused = r.refused);
    } on Object {
      // the clips are kept; the next opening tries again
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// The reason the first waiting clip has no words yet, when the phone has tried and failed.
  String? _stuckBecause(List<BookmarkClip> clips) {
    for (final b in clips) {
      if (b.waitingForWords && b.transcribeError != null) {
        return b.transcribeError;
      }
    }
    return null;
  }

  Future<void> _tune(ListenKit kit, BookmarkClip b) async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => BookmarkPortionScreen(kit: kit, uuid: b.uuid),
      ),
    );
    if (added == true) widget.onAdded?.call();
  }

  @override
  Widget build(BuildContext context) {
    final kit = ListenScope.of(context)?.kit;
    if (kit == null || _items.isEmpty) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final clips = _clips(kit);
        if (clips.isEmpty) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final shown = _all ? clips : clips.take(2).toList();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SurfaceCard(
            color: scheme.secondaryContainer,
            child: Column(
              children: [
                for (final b in shown) _row(context, kit, b),
                if (clips.length > shown.length)
                  TextButton(
                    key: const ValueKey('work-bookmarks-more'),
                    onPressed: () => setState(() => _all = true),
                    child: Text(
                      context.tr('app.listen.work_bm_more', {
                        'n': clips.length - shown.length,
                      }),
                    ),
                  ),
                if (clips.any((b) => b.waitingForWords))
                  _waiting(context, kit, clips),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, ListenKit kit, BookmarkClip b) {
    final scheme = Theme.of(context).colorScheme;
    final ready = !b.waitingForWords && b.hasWords;
    return ListTile(
      dense: true,
      key: ValueKey('work-bookmark-${b.uuid}'),
      leading: const Icon(Ti.bookmark),
      title: Text(
        ready ? b.transcript : context.tr('app.listen.work_bm_waiting'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          clock(b.position),
          if (b.chapterTitle.isNotEmpty) b.chapterTitle,
        ].join(' · '),
      ),
      trailing: Chip(
        visualDensity: VisualDensity.compact,
        backgroundColor: ready
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        label: Text(
          context.tr(
            ready ? 'app.listen.work_bm_ready' : 'app.listen.work_bm_pending',
          ),
        ),
      ),
      onTap: () => _tune(kit, b),
    );
  }

  Widget _waiting(
    BuildContext context,
    ListenKit kit,
    List<BookmarkClip> clips,
  ) {
    final stuck = _stuckBecause(clips);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_working) const LinearProgressIndicator(),
          if (_refused != null && !_working)
            Text(context.tr(transcribeRefusalToken(_refused!)))
          else if (!_working && stuck != null)
            // the phone tried and could not: say why, in words, not only that it is waiting
            Text(context.tr(bookmarkErrorToken(stuck))),
          if (!_working)
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!kit.prefs.allowOnlineSpeech && _voiceSettingsHelp(stuck))
                  TextButton(
                    onPressed: () async {
                      await kit.prefs.setAllowOnlineSpeech(true);
                      if (mounted) await _putWords(kit);
                    },
                    child: Text(context.tr('app.listen.allow_online_speech')),
                  ),
                if (_voiceSettingsHelp(stuck))
                  TextButton(
                    onPressed: kit.player.openVoiceSettings,
                    child: Text(context.tr('app.listen.open_voice_settings')),
                  ),
                TextButton(
                  onPressed: () => _putWords(kit),
                  child: Text(context.tr('app.listen.transcribe_now')),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Whether the phone's voice settings (the speech model download) or online recognition would fix [error].
bool _voiceSettingsHelp(String? error) =>
    error == 'language' || error == 'online_not_allowed';

/// The words for why transcription did not run. Pure, so each is tested.
String transcribeRefusalToken(String why) => switch (why) {
  'battery' => 'app.listen.transcribe_battery',
  'playing' => 'app.listen.transcribe_playing',
  'thermal' => 'app.listen.transcribe_thermal',
  _ => 'app.listen.transcribe_unavailable',
};
