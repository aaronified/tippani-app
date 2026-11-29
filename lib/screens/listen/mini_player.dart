import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import 'abs_look.dart';
import 'cover_color.dart';
import 'listen_format.dart';
import 'player_screen.dart';
import '../../theme/tabler.dart';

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
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openPlayer(context, kit),
          child: Container(
            height: 120,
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
            child: Stack(
              children: [
                // the cover, 46 square
                Positioned(
                  left: 24,
                  bottom: 68,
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
                // title and author, left of the controls
                Positioned(
                  left: 80,
                  right: 128 + 10,
                  bottom: 76,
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
                // jump back, play, jump forward
                Positioned(
                  right: 24,
                  bottom: 70,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: context.tr('app.listen.jump_back'),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () =>
                              kit.player.jump(-prefs.jumpBack.toDouble()),
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Opacity(
                              opacity: 0.75,
                              child: Icon(Ti.rotate, size: 29, color: absFg),
                            ),
                          ),
                        ),
                      ),
                      Tooltip(
                        message: s.playing
                            ? context.tr('app.listen.pause')
                            : context.tr('app.listen.play'),
                        child: GestureDetector(
                          onTap: kit.player.toggle,
                          child: PlayDisc(
                            colour: _cover,
                            size: 40,
                            icon: s.playing
                                ? Ti.playerPauseFilled
                                : Ti.playerPlayFilled,
                            iconSize: 24,
                            loading: s.buffering,
                            margin: 1,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: context.tr('app.listen.jump_forward'),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () =>
                              kit.player.jump(prefs.jumpForward.toDouble()),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Opacity(
                              opacity: 0.75,
                              child: Transform.flip(
                                flipX: true,
                                child: const Icon(
                                  Ti.rotate,
                                  size: 29,
                                  color: absFg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // the times and the bar
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 35,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(clock(elapsed), style: absTime),
                          Text('-${clock(remaining)}', style: absTime),
                        ],
                      ),
                      AbsBar(
                        played: length <= 0
                            ? 0
                            : (inBar / length).clamp(0.0, 1.0),
                        ready: local ? 1 : 0,
                      ),
                    ],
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
