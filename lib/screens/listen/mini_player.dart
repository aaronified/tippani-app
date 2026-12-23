import 'dart:math' as math;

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
import '../../theme/material_surface.dart';

/// The bar above the tabs while a book is loaded, in the tab bar's own material and type (ADR-0130): the cover, the
/// title ("title | chapter", scrolling when it is long) and the author, the jump buttons and the play button (in the
/// cover's colour), and under them the times, a thin bar and the close button. The poster's colours glow faintly in
/// it. A tap anywhere else opens the full player.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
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
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final light = theme.brightness == Brightness.light;
        final ink = scheme.onSurface;
        final time = theme.textTheme.bodySmall!.copyWith(
          color: scheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
        final titleStyle = theme.textTheme.titleSmall!.copyWith(
          color: ink,
          height: 1.5,
        );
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
        // the transport grows with the reader's text (ADR-0127): the rings, the disc and their slots by one measure
        final scaler = MediaQuery.textScalerOf(context);
        final ring = scaler.scale(IconSizes.feature);
        final disc = ring + 12;
        final slot = Size(ring + 10, math.max(48, ring));
        // the close button's box: as wide as a jump button, so it stands under the one at the end, and no wider than
        // its glyph needs at large text, which the bar beside it pays for
        final closeGlyph = scaler.scale(IconSizes.dense);
        final closeBox = Size(
          math.max(44, closeGlyph + 8),
          math.max(40, closeGlyph + 8),
        );
        Widget jump(Widget icon, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox.fromSize(
              size: slot,
              child: Center(child: icon),
            ),
          ),
        );
        final transport = [
          jump(
            JumpIcon(color: ink, seconds: prefs.jumpBack, forward: false),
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
                size: disc,
                icon: s.playing ? Ti.playerPauseFilled : Ti.playerPlayFilled,
                iconSize: IconSizes.standard,
                loading: s.buffering,
                margin: 1,
              ),
            ),
          ),
          jump(
            JumpIcon(color: ink, seconds: prefs.jumpForward, forward: true),
            context.tr('app.listen.jump_forward'),
            () => kit.player.jump(prefs.jumpForward.toDouble()),
          ),
        ];
        final cover = SizedBox(
          key: const ValueKey('mini-cover'),
          width: 46,
          height: 46,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: s.coverUrl.isEmpty
                ? const ColoredBox(color: Color(0xFF1A1A1A))
                : coverImage(
                    s.coverUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: Color(0xFF1A1A1A)),
                  ),
          ),
        );
        final names = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: scaler.scale(titleStyle.fontSize!) * 1.5,
              child: AbsMarquee(text: title, center: false, style: titleStyle),
            ),
            Text(
              s.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall!.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.2,
              ),
            ),
          ],
        );
        // cover, title and buttons on one line while the title keeps room to be read beside them; where large text has
        // grown the buttons past that, they take a line of their own under it
        final top = LayoutBuilder(
          builder: (context, box) {
            final room = box.maxWidth - 46 - 12 - 8 - slot.width * 2 - disc - 2;
            final below =
                ring > IconSizes.feature * 1.15 && room < scaler.scale(150);
            if (!below) {
              return Row(
                children: [
                  cover,
                  const SizedBox(width: 12),
                  Expanded(child: names),
                  const SizedBox(width: 8),
                  ...transport,
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    cover,
                    const SizedBox(width: 12),
                    Expanded(child: names),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(spacing: 16, children: transport),
                ),
              ],
            );
          },
        );
        // a time is drawn smaller rather than wrapped where the two do not fit at very large text
        Widget clockText(String text) => Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, maxLines: 1, style: time),
          ),
        );
        final close = Semantics(
          // a node of its own: inside the card it would be read as part of the card's own press
          container: true,
          button: true,
          label: context.tr('app.listen.close_player'),
          excludeSemantics: true,
          child: Tooltip(
            message: context.tr('app.listen.close_player'),
            child: GestureDetector(
              key: const ValueKey('mini-close'),
              behavior: HitTestBehavior.opaque,
              onTap: kit.player.close,
              child: SizedBox.fromSize(
                size: closeBox,
                child: Center(
                  child: Icon(
                    Ti.x,
                    size: IconSizes.dense,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openPlayer(context, kit),
          // the same surface, hairline and shadow as the tabs under it
          child: FloatingControl(
            radius: TopBarUnit.radius,
            child: Stack(
              children: [
                Positioned.fill(child: _glows(light)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  // one block: a row (cover, title and author, the three buttons) on one middle line, then the times and
                  // the bar with the close button at their end, with nothing fixed to a corner
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      top,
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  spacing: 8,
                                  children: [
                                    clockText(clock(elapsed)),
                                    clockText(remainingClock(remaining)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                AbsBar(
                                  played: length <= 0
                                      ? 0
                                      : (inBar / length).clamp(0.0, 1.0),
                                  ready: local ? 1 : 0,
                                  cursor: scheme.primary,
                                  track: ink.withValues(alpha: 0.16),
                                  readyColor: ink.withValues(alpha: 0.28),
                                ),
                              ],
                            ),
                          ),
                          close,
                        ],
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
    // one drawing, grown with the reader's text as every glyph is: the ring and the number in it by the same measure
    final side = MediaQuery.textScalerOf(context).scale(size);
    return Semantics(
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: side,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              forward ? Ti.rotateClockwise : Ti.rotate,
              size: side,
              applyTextScaling: false,
              color: color,
            ),
            Padding(
              // the arrowhead takes the top of the ring, so the number sits a little low
              padding: EdgeInsets.only(top: side * 0.08),
              child: Text(
                '$seconds',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: color,
                  fontSize: side * 0.34,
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
