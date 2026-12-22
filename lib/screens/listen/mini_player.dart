import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../theme/tabler.dart';
import 'abs_cover.dart';
import 'abs_look.dart';
import 'cover_color.dart';
import 'listen_format.dart';
import 'player_screen.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/elevation.dart';

/// The bar above the tabs while a book is loaded, laid out and sized as the Audiobookshelf app's minimised player in
/// its black theme: a 120-high block with the cover, the title ("title | chapter", scrolling when it is long) and the
/// author, the jump buttons and the play button (in the cover's colour), and under them the times and a thin bar. A
/// tap anywhere else opens the full player.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.kit});

  final ListenKit kit;

  /// The strip above the card that holds the close button, which sits across the card's top edge. It is part of the
  /// widget's height, so a page that ends above the player ends above this strip too.
  static const double closeRise = 18;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  static const double _radius = 22;

  CoverColor _cover = CoverColor.fallback;
  PosterTint _tint = PosterTint.fallback;
  String _coverFor = '';

  void _readColour(String url) {
    if (url == _coverFor) return;
    _coverFor = url;
    if (url.isEmpty) {
      _cover = CoverColor.fallback;
      _tint = PosterTint.fallback;
      return;
    }
    CoverColor.ofUrl(url).then((c) {
      if (mounted && _coverFor == url) setState(() => _cover = c);
    });
    PosterTint.ofUrl(url).then((t) {
      if (mounted && _coverFor == url) setState(() => _tint = t);
    });
  }

  /// The plum-tinted surface the glows sit on: dark in the dark theme, a pale plum in the light one.
  static const _surfaceDark = Color(0xFF342838);
  static const _surfaceLight = Color(0xFFECE2EE);
  static const _inkLight = Color(0xFF1D1A20);

  /// The faint colour of the poster: three dark accents as soft glows in different corners, none stronger than
  /// half, fading to nothing, so the bar reads as one surface with uneven light in it.
  static const _glowAt = [
    Alignment(-0.72, -0.4),
    Alignment(0.1, 1.9),
    Alignment(1.1, -0.64),
  ];
  Widget _glows(bool light) {
    final accents = _tint.accents(light: light);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < accents.length; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: _glowAt[i],
                radius: 0.48,
                transform: _Wide(_glowAt[i], 0.3, 0.48),
                colors: [
                  accents[i].withValues(alpha: 0.5),
                  accents[i].withValues(alpha: 0),
                ],
              ),
            ),
          ),
      ],
    );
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
        final light = Theme.of(context).brightness == Brightness.light;
        final ink = light ? _inkLight : absFg;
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
            child: SizedBox(width: 42, height: 48, child: Center(child: icon)),
          ),
        );
        final card = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openPlayer(context, kit),
          // a card that floats over the page: a little see-through, softened behind, with a deep shadow
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_radius),
              boxShadow: Elevation.boxShadowsOf(context, Lift.floating),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_radius),
                    border: Border.all(color: const Color(0x0DFFFFFF)),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: (light ? _surfaceLight : _surfaceDark)
                              .withValues(alpha: 0.72),
                        ),
                      ),
                      Positioned.fill(child: _glows(light)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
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
                                        ? const ColoredBox(
                                            color: Color(0xFF1A1A1A),
                                          )
                                        : coverImage(
                                            s.coverUrl,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) =>
                                                const ColoredBox(
                                                  color: Color(0xFF1A1A1A),
                                                ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        height:
                                            MediaQuery.textScalerOf(context)
                                                .scale(13.6) *
                                            1.5,
                                        child: AbsMarquee(
                                          text: title,
                                          center: false,
                                          style: TextStyle(
                                            color: ink,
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
                                          color: ink.withValues(
                                            alpha: light ? 0.7 : 0.75,
                                          ),
                                          fontSize: 12,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                jump(
                                  JumpIcon(
                                    color: ink,
                                    seconds: prefs.jumpBack,
                                    forward: false,
                                  ),
                                  context.tr('app.listen.jump_back'),
                                  () => kit.player.jump(
                                    -prefs.jumpBack.toDouble(),
                                  ),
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
                                  JumpIcon(
                                    color: ink,
                                    seconds: prefs.jumpForward,
                                    forward: true,
                                  ),
                                  context.tr('app.listen.jump_forward'),
                                  () => kit.player.jump(
                                    prefs.jumpForward.toDouble(),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  clock(elapsed),
                                  style: absTime.copyWith(color: ink),
                                ),
                                Text(
                                  '-${clock(remaining)}',
                                  style: absTime.copyWith(color: ink),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            AbsBar(
                              played: length <= 0
                                  ? 0
                                  : (inBar / length).clamp(0.0, 1.0),
                              ready: local ? 1 : 0,
                              cursor: ink,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final surface = light ? _surfaceLight : _surfaceDark;
        return Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: MiniPlayer.closeRise),
              child: card,
            ),
            Positioned(
              top: 0,
              right: 6,
              width: 44,
              height: 40,
              child: Semantics(
                button: true,
                label: context.tr('app.listen.close_player'),
                excludeSemantics: true,
                child: Tooltip(
                  message: context.tr('app.listen.close_player'),
                  child: GestureDetector(
                    key: const ValueKey('mini-close'),
                    behavior: HitTestBehavior.opaque,
                    onTap: kit.player.close,
                    // a small round button across the card's corner; the hit area is the whole 44 by 40
                    child: Align(
                      alignment: const Alignment(0, -0.8),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: surface,
                          border: Border.all(
                            color: ink.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Icon(Ti.x, size: IconSizes.inline, color: ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Stretches a radial gradient sideways, so a round glow becomes the wide soft ellipse of a bar.
class _Wide extends GradientTransform {
  const _Wide(this.center, this.across, this.down);

  final Alignment center;
  final double across, down;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    final c = center.withinRect(bounds);
    final sx = (across * bounds.width) / (down * bounds.shortestSide);
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(sx, 1, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }
}

/// A circular arrow with the number of seconds it jumps inside it: back turns anticlockwise, forward clockwise.
class JumpIcon extends StatelessWidget {
  const JumpIcon({
    super.key,
    required this.seconds,
    required this.forward,
    this.size = IconSizes.feature,
    this.color = absFg,
  });

  final Color color;

  final int seconds;
  final bool forward;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              forward ? Ti.rotateClockwise : Ti.rotate,
              size: size,
              color: color,
            ),
            Padding(
              // the arrowhead takes the top of the ring, so the number sits a little low
              padding: EdgeInsets.only(top: size * 0.08),
              // the number is part of the drawing: it keeps to the ring whatever the reader's text size
              child: Text(
                '$seconds',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: color,
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
