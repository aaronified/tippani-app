import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../theme/tabler.dart';
import 'abs_look.dart';
import 'cover_color.dart';
import 'listen_format.dart';
import 'player_screen.dart';
import '../../theme/icon_sizes.dart';

/// The bar above the tabs while a book is loaded, laid out and sized as the Audiobookshelf app's minimised player in
/// its black theme: a 120-high block with the cover, the title ("title | chapter", scrolling when it is long) and the
/// author, the jump buttons and the play button (in the cover's colour), and under them the times and a thin bar. A
/// tap anywhere else opens the full player.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  CoverColor _cover = CoverColor.fallback;
  String _coverFor = '';

  void _readColour(String url) {
    if (url == _coverFor) return;
    _coverFor = url;
    if (url.isEmpty) {
      _cover = CoverColor.fallback;
      return;
    }
    CoverColor.ofUrl(url).then((c) {
      if (mounted && _coverFor == url) setState(() => _cover = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit;
    return ListenableBuilder(
      listenable: Listenable.merge([kit.player, kit.prefs]),
      builder: (context, _) {
        final s = kit.player.state;
        if (s == null) return const SizedBox.shrink();
        _readColour(s.coverUrl);
        final ch = s.chapter;
        final prefs = kit.prefs;
        final pos = kit.player.position;
        final useChapter = prefs.chapterTrack && ch != null;
        final start = useChapter ? ch.start : 0.0;
        final length = useChapter ? ch.length : s.duration;
        final inBar = (pos - start).clamp(0.0, length <= 0 ? 1.0 : length);
        final scale = prefs.scaleBySpeed;
        final elapsed = atSpeed(inBar, s.speed, scale: scale);
        final remaining = atSpeed(length - inBar, s.speed, scale: scale);
        final local = s.playMethod == 'local';
        final title = ch == null || ch.title.isEmpty
            ? s.title
            : '${s.title} | ${ch.title}';
        Widget jump(Widget icon, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: 42,
              height: 48,
              child: Center(child: Opacity(opacity: 0.75, child: icon)),
            ),
          ),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openPlayer(context, kit),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
            decoration: const BoxDecoration(
              color: absBlack,
              boxShadow: [
                BoxShadow(
                  color: Color(0x55111111),
                  offset: Offset(0, -8),
                  blurRadius: 8,
                ),
              ],
            ),
            // one block: a row (cover, title and author, the three buttons) on one middle line, then the times and
            // the bar, with nothing fixed to a corner, so nothing can overlap or leave a gap
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      key: const ValueKey('mini-cover'),
                      width: 46,
                      height: 46,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: s.coverUrl.isEmpty
                            ? const ColoredBox(color: Color(0xFF1A1A1A))
                            : Image.network(
                                s.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const ColoredBox(color: Color(0xFF1A1A1A)),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 13.6 * 1.5,
                            child: AbsMarquee(
                              text: title,
                              center: false,
                              style: const TextStyle(
                                color: absFg,
                                fontSize: 13.6,
                                height: 1.5,
                              ),
                            ),
                          ),
                          Text(
                            s.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: absFg.withValues(alpha: 0.75),
                              fontSize: 12,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    jump(
                      const Icon(
                        Ti.rotate,
                        size: IconSizes.standard,
                        color: absFg,
                      ),
                      context.tr('app.listen.jump_back'),
                      () => kit.player.jump(-prefs.jumpBack.toDouble()),
                    ),
                    Tooltip(
                      message: s.playing
                          ? context.tr('app.listen.pause')
                          : context.tr('app.listen.play'),
                      child: GestureDetector(
                        key: const ValueKey('mini-play'),
                        onTap: kit.player.toggle,
                        child: PlayDisc(
                          colour: _cover,
                          size: 44,
                          icon: s.playing
                              ? Ti.playerPauseFilled
                              : Ti.playerPlayFilled,
                          iconSize: IconSizes.standard,
                          loading: s.buffering,
                          margin: 1,
                        ),
                      ),
                    ),
                    jump(
                      Transform.flip(
                        flipX: true,
                        child: const Icon(
                          Ti.rotate,
                          size: IconSizes.standard,
                          color: absFg,
                        ),
                      ),
                      context.tr('app.listen.jump_forward'),
                      () => kit.player.jump(prefs.jumpForward.toDouble()),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(clock(elapsed), style: absTime),
                    Text('-${clock(remaining)}', style: absTime),
                  ],
                ),
                const SizedBox(height: 2),
                AbsBar(
                  played: length <= 0 ? 0 : (inBar / length).clamp(0.0, 1.0),
                  ready: local ? 1 : 0,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
