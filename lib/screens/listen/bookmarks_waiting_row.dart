import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_scope.dart';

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

  @override
  Widget build(BuildContext context) {
    final kit = ListenScope.of(context)?.kit;
    if (kit == null) return const SizedBox.shrink();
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
                ],
                if (!_working)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _run,
                      child: Text(context.tr('app.listen.transcribe_now')),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The words for why transcription did not run. Pure, so each is tested.
String transcribeRefusalToken(String why) => switch (why) {
  'battery' => 'app.listen.transcribe_battery',
  'playing' => 'app.listen.transcribe_playing',
  'thermal' => 'app.listen.transcribe_thermal',
  _ => 'app.listen.transcribe_unavailable',
};
