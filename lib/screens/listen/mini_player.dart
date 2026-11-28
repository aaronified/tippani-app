import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import 'abs_cover.dart';
import 'player_screen.dart';

/// The bar above the tabs while a book is loaded: cover, "title | chapter", author, jump back, play or pause,
/// jump forward, and a thin track. A tap opens the full player.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.kit});

  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([kit.player, kit.prefs]),
      builder: (context, _) {
        final s = kit.player.state;
        if (s == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final ch = s.chapter;
        final fraction = s.duration <= 0
            ? 0.0
            : (kit.player.position / s.duration).clamp(0.0, 1.0);
        return Material(
          color: scheme.surfaceContainerHigh,
          child: InkWell(
            onTap: () => openPlayer(context, kit),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
                  child: Row(
                    children: [
                      AbsCover(
                        uri: s.coverUrl.isEmpty
                            ? null
                            : Uri.tryParse(s.coverUrl),
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ch == null || ch.title.isEmpty
                                  ? s.title
                                  : '${s.title} | ${ch.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            Text(
                              s.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('app.listen.jump_back'),
                        icon: const Icon(Icons.replay),
                        onPressed: () =>
                            kit.player.jump(-kit.prefs.jumpBack.toDouble()),
                      ),
                      IconButton(
                        tooltip: s.playing
                            ? context.tr('app.listen.pause')
                            : context.tr('app.listen.play'),
                        icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
                        onPressed: kit.player.toggle,
                      ),
                      IconButton(
                        tooltip: context.tr('app.listen.jump_forward'),
                        icon: const Icon(Icons.refresh),
                        onPressed: () =>
                            kit.player.jump(kit.prefs.jumpForward.toDouble()),
                      ),
                    ],
                  ),
                ),
                LinearProgressIndicator(value: fraction, minHeight: 2),
              ],
            ),
          ),
        );
      },
    );
  }
}
