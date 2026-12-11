import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart' show ListenKit;
import '../../listen/listen_scope.dart';
import 'bookmarks_links.dart' show BookmarksLink;
import 'bookmarks_screen.dart' show bookmarkErrorToken;

/// At the top of Pending imports: audiobook bookmarks that are waiting for their words, and the words that are
/// ready to be queued. Opening the screen puts words to the waiting clips (the native side refuses below 15%
/// battery and while a book plays, and says which) and queues each finished one as its own batch.
class BookmarksWaitingRow extends StatefulWidget {
  const BookmarksWaitingRow({super.key, this.onQueued});

  /// Called when bookmarks were added to the queue, so the screen can list them.
  final VoidCallback? onQueued;

  @override
  State<BookmarksWaitingRow> createState() => _BookmarksWaitingRowState();
}

class _BookmarksWaitingRowState extends State<BookmarksWaitingRow> {
  bool _working = false;
  String? _refused;
  bool _tried = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tried) {
      _tried = true;
      // opening the queue is one of the events transcription runs on
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run();
      });
    }
  }

  Future<void> _run() async {
    final scope = ListenScope.of(context);
    final kit = scope?.kit;
    final pipeline = kit?.bookmarks;
    if (kit == null || _working) return;
    await kit.player.refreshBookmarks();
    if (kit.player.bookmarks.isEmpty || !mounted) return;
    setState(() {
      _working = true;
      _refused = null;
    });
    try {
      if (kit.player.waitingForWords > 0) {
        final r = await kit.player.transcribePending();
        if (mounted) setState(() => _refused = r.refused);
      }
      if (pipeline != null) {
        final n = await pipeline.sendTranscribed();
        if (n > 0) widget.onQueued?.call();
      }
    } on Object {
      // the words are kept; the next opening tries again
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// The reason the first waiting clip has no words yet, when the phone has tried and failed.
  String? _stuckBecause(ListenKit kit) {
    for (final b in kit.player.bookmarks) {
      if (b.waitingForWords && b.transcribeError != null) {
        return b.transcribeError;
      }
    }
    return null;
  }

  /// One tap to allow online recognition, offered when that is what would let the clip get its words.
  bool _canAllowOnline(ListenKit kit) =>
      !kit.prefs.allowOnlineSpeech && _voiceSettingsHelp(_stuckBecause(kit));

  @override
  Widget build(BuildContext context) {
    final kit = ListenScope.of(context)?.kit;
    if (kit == null) return const SizedBox.shrink();
    // the bookmarks are always reachable from here, whether or not any waits for its words
    return Column(
      children: [
        ListenableBuilder(
          listenable: kit.player,
          builder: (context, _) => kit.player.bookmarks.isEmpty
              ? const SizedBox.shrink()
              : BookmarksLink(kit: kit, padded: true),
        ),
        _waiting(context, kit),
      ],
    );
  }

  Widget _waiting(BuildContext context, ListenKit kit) {
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final waiting = kit.player.waitingForWords;
        if (waiting == 0) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('app.listen.bookmarks_waiting', {'n': waiting}),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (_working) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(),
                ],
                if (_refused != null && !_working) ...[
                  const SizedBox(height: 4),
                  Text(context.tr(transcribeRefusalToken(_refused!))),
                ] else if (!_working && _stuckBecause(kit) != null) ...[
                  // the phone tried and could not: say why, in words, not only that it is waiting
                  const SizedBox(height: 4),
                  Text(context.tr(bookmarkErrorToken(_stuckBecause(kit)))),
                ],
                if (!_working)
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (_canAllowOnline(kit))
                        TextButton(
                          onPressed: () async {
                            await kit.prefs.setAllowOnlineSpeech(true);
                            if (mounted) await _run();
                          },
                          child: Text(
                            context.tr('app.listen.allow_online_speech'),
                          ),
                        ),
                      if (_voiceSettingsHelp(_stuckBecause(kit)))
                        TextButton(
                          onPressed: kit.player.openVoiceSettings,
                          child: Text(
                            context.tr('app.listen.open_voice_settings'),
                          ),
                        ),
                      TextButton(
                        onPressed: _run,
                        child: Text(context.tr('app.listen.transcribe_now')),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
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
