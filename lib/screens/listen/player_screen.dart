import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/player_state.dart';
import 'cover_color.dart';
import 'listen_format.dart';
import 'player_sheets.dart';

/// Opens the full-screen player over whatever is showing.
Future<void> openPlayer(BuildContext context, ListenKit kit) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PlayerScreen(kit: kit),
      ),
    );

// The Audiobookshelf app's dark theme, value for value (assets/tailwind.css and AudioPlayer.vue in
// advplyr/audiobookshelf-app). The player does not take the phone's colours: it is that app's, as the owner asked.
const _fg = Color(0xFFE6EDF3);
const _fgMuted = Color(0xFF8E9399);
const _trackBase = Color(0x806B7280); // track at 50%
const _trackCursor = Color(0xFFE5E7EB);
const _success = Color(0xFF4CAF50);
const _shade = Color(0xFF262626);
const _playIcon = Color(0xFF232323); // --color-primary
const _mono = 'monospace';

/// The full-screen player, laid out as the Audiobookshelf app's: the screen is the cover's average colour under a
/// fade to dark; the cover sits above the middle with the title and author under it; then the whole-book bar, the
/// chapter bar, the five controls and the row of bookmark, speed, sleep timer and chapters. All sizes are that app's.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  Timer? _tick;

  /// The position under the thumb while it is being dragged, in the bar's own seconds.
  double? _drag;

  CoverColor _cover = CoverColor.fallback;
  String _coverFor = '';

  @override
  void initState() {
    super.initState();
    // the bar moves between the once-a-second reports
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted && widget.kit.player.playing && _drag == null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _methodLabel(BuildContext context, String m) => switch (m) {
    'local' => context.tr('app.listen.play_local'),
    'transcode' => context.tr('app.listen.play_transcode'),
    _ => context.tr('app.listen.play_direct'),
  };

  /// Reads the cover's average colour once per cover.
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
    final player = widget.kit.player;
    final prefs = widget.kit.prefs;
    return ListenableBuilder(
      listenable: Listenable.merge([player, prefs]),
      builder: (context, _) {
        final s = player.state;
        if (s == null) {
          // the player was closed from here, or from the notification
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
          return const Scaffold(body: SizedBox.shrink());
        }
        _readColour(s.coverUrl);
        return Scaffold(
          backgroundColor: _cover.color,
          body: GestureDetector(
            // a swipe down of more than 100 px closes it to the mini player
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 700) Navigator.of(context).pop();
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // --gradient-audio-player: clear at the top, the dark grey from 80% down
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), _shade],
                      stops: [0, 0.8],
                    ),
                  ),
                ),
                SafeArea(child: _screen(context, s)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _screen(BuildContext context, PlayerState s) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final landscape = w > h;
        // the cover: that app's fullscreenBookCoverWidth, with its standard 1:1.6 box
        const ratio = 1.6;
        double coverW;
        if (!landscape) {
          final side = 20 + (w - 20) * 0.375;
          coverW = w - side;
          if (coverW * ratio > h - 400) coverW = (h - 400) / ratio;
        } else {
          coverW = 190 * ((h - 200) / 651);
        }
        coverW = math.max(coverW, 60);
        final coverH = coverW * ratio;
        final x0 = landscape ? w / 2 : 0.0;
        final colW = landscape ? w / 2 : w;
        final prefs = widget.kit.prefs;
        final light = _cover.isLight;
        final topInk = light ? const Color(0xBF000000) : _fg;

        final pad = math.max(0.0, (260 - coverH) / 260 * 40);
        final titleSize = landscape
            ? 19.2
            : (coverH / 260 * 20).clamp(12.8, 20.8);
        final authorSize = landscape
            ? 16.0
            : (coverH / 260 * 16).clamp(9.6, 16.0);
        final ch = s.chapter;

        return Stack(
          children: [
            // collapse, method, more
            Positioned(
              top: 16,
              left: 16,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Tooltip(
                  message: context.tr('app.listen.collapse'),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    size: 48,
                    color: topInk,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 16,
              left: 0,
              right: 0,
              child: Text(
                _methodLabel(context, s.playMethod).toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.5,
                  color: topInk.withValues(alpha: 0.75),
                ),
              ),
            ),
            Positioned(
              top: 24,
              right: 16,
              child: GestureDetector(
                onTap: () => showPlayerSettingsSheet(context, widget.kit),
                child: Tooltip(
                  message: context.tr('app.listen.player_settings'),
                  child: Icon(Icons.more_vert, size: 30, color: topInk),
                ),
              ),
            ),
            // the cover
            if (landscape)
              Positioned(
                left: 25,
                top: 50,
                width: w / 2 - 25,
                height: h - 85,
                child: _CoverBox(url: s.coverUrl, radius: 16, contain: true),
              )
            else
              Positioned(
                left: (w - coverW) / 2,
                top: h / 2 - 120 - coverH / 2,
                width: coverW,
                height: coverH,
                child: _CoverBox(url: s.coverUrl, radius: 16),
              ),
            if (s.syncFailed)
              Positioned(
                left: landscape ? 25 : (w - coverW) / 2,
                top: landscape ? 50 : h / 2 - 120 - coverH / 2,
                width: landscape ? w / 2 - 25 : coverW,
                height: landscape ? h - 85 : coverH,
                child: Tooltip(
                  message: context.tr('app.listen.sync_failed_title'),
                  child: GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(context.tr('app.listen.sync_failed_title')),
                        content: Text(context.tr('app.listen.sync_failed')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(context.tr('app.common.ok')),
                          ),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.error,
                        size: 30,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              ),
            // title and author, under the cover
            Positioned(
              left: landscape ? x0 : w * 0.1,
              width: landscape ? colW : w * 0.8,
              bottom: h / 2 - coverH / 2 + 50 + pad,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ch?.title.isNotEmpty == true ? ch!.title : s.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _fg,
                      fontSize: titleSize,
                      height: 1.5,
                    ),
                  ),
                  if (s.author.isNotEmpty)
                    Text(
                      s.author,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _fg.withValues(alpha: 0.75),
                        fontSize: authorSize,
                        height: 1.2,
                      ),
                    ),
                ],
              ),
            ),
            // the whole-book bar, when both bars are on
            if (prefs.totalTrack && prefs.chapterTrack && s.duration > 0)
              Positioned(
                left: x0,
                width: colW,
                bottom: 215,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _timesAndBar(
                    left: clock(
                      atSpeed(
                        widget.kit.player.position,
                        s.speed,
                        scale: prefs.scaleBySpeed,
                      ),
                    ),
                    right:
                        '-${clock(atSpeed(s.duration - widget.kit.player.position, s.speed, scale: prefs.scaleBySpeed))}',
                    fraction: (widget.kit.player.position / s.duration).clamp(
                      0.0,
                      1.0,
                    ),
                    height: 4,
                  ),
                ),
              ),
            // the lower block: chapter bar at its top, then the controls and the bottom row
            Positioned(
              left: x0,
              width: colW,
              bottom: 0,
              height: 200,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: _chapterBar(context, s),
              ),
            ),
            Positioned(
              left: x0,
              width: colW,
              bottom: 78,
              child: _controls(context, s),
            ),
            Positioned(
              left: x0,
              width: colW,
              bottom: 32,
              child: _bottomRow(context, s),
            ),
          ],
        );
      },
    );
  }

  /// The times above a rounded bar, as that app draws them: monospace 0.8rem, the bar 4 or 6 high.
  Widget _timesAndBar({
    required String left,
    required String right,
    required double fraction,
    required double height,
  }) {
    const timeStyle = TextStyle(fontFamily: _mono, fontSize: 12.8, color: _fg);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(left, style: timeStyle),
            Text(right, style: timeStyle),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                const Positioned.fill(child: ColoredBox(color: _trackBase)),
                FractionallySizedBox(
                  widthFactor: fraction,
                  child: const ColoredBox(color: _trackCursor),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chapterBar(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final pos = kit.player.position;
    final ch = s.chapter;
    final useChapter = prefs.chapterTrack && ch != null;
    final barStart = useChapter ? ch.start : 0.0;
    final barLength = useChapter ? ch.length : s.duration;
    final inBar = (_drag ?? (pos - barStart)).clamp(
      0.0,
      barLength <= 0 ? 1.0 : barLength,
    );
    final scale = prefs.scaleBySpeed;
    final elapsed = atSpeed(inBar, s.speed, scale: scale);
    final remaining = atSpeed(barLength - inBar, s.speed, scale: scale);
    final fraction = barLength <= 0 ? 0.0 : (inBar / barLength).clamp(0.0, 1.0);
    const timeStyle = TextStyle(fontFamily: _mono, fontSize: 12.8, color: _fg);
    return Align(
      alignment: Alignment.topCenter,
      child: LayoutBuilder(
        builder: (context, box) {
          double toSeconds(double dx) =>
              (dx / box.maxWidth).clamp(0.0, 1.0) * barLength;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(clock(elapsed), style: timeStyle),
                  Text('-${clock(remaining)}', style: timeStyle),
                ],
              ),
              // the bar is 6 high; its touch target is the 28 the thumb has in that app
              GestureDetector(
                key: const ValueKey('player-bar'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: barLength <= 0
                    ? null
                    : (d) =>
                          setState(() => _drag = toSeconds(d.localPosition.dx)),
                onHorizontalDragUpdate: barLength <= 0
                    ? null
                    : (d) =>
                          setState(() => _drag = toSeconds(d.localPosition.dx)),
                // the book moves on release, not while dragging
                onHorizontalDragEnd: barLength <= 0
                    ? null
                    : (_) {
                        final to = _drag ?? inBar;
                        setState(() => _drag = null);
                        kit.player.seek(barStart + to);
                      },
                onTapUp: barLength <= 0
                    ? null
                    : (d) => kit.player.seek(
                        barStart + toSeconds(d.localPosition.dx),
                      ),
                child: SizedBox(
                  height: 28,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          height: 6,
                          child: Stack(
                            children: [
                              const Positioned.fill(
                                child: ColoredBox(color: _trackBase),
                              ),
                              FractionallySizedBox(
                                widthFactor: fraction,
                                child: const ColoredBox(color: _trackCursor),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: (fraction * box.maxWidth - 7).clamp(
                          0.0,
                          math.max(0.0, box.maxWidth - 14),
                        ),
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: const BoxDecoration(
                            color: _trackCursor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _controls(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final hasCh = s.hasChapters;
    final light = _cover.isLight;
    final hasNext = hasCh && (s.chapterIndex + 1 < s.chapters.length);
    final busy = s.buffering;
    Widget jump(Widget icon, int seconds, VoidCallback onTap, String tip) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: Opacity(
              opacity: busy ? 0.1 : 0.75,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(dimension: 38.4, child: icon),
                  const SizedBox(height: 2),
                  Text(
                    jumpLabel(seconds),
                    style: const TextStyle(
                      color: _fg,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    Widget chapterButton(IconData icon, String tip, bool on, VoidCallback f) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? f : null,
          child: Tooltip(
            message: tip,
            child: Opacity(
              opacity: on && !busy ? 0.75 : 0.1,
              child: Icon(icon, size: 32, color: _fg),
            ),
          ),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 414),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              chapterButton(
                Icons.first_page,
                context.tr('app.listen.previous_chapter'),
                hasCh,
                () => kit.player.skipChapter(-1),
              ),
              jump(
                const Icon(Icons.replay, size: 38.4, color: _fg),
                prefs.jumpBack,
                () => kit.player.jump(-prefs.jumpBack.toDouble()),
                context.tr('app.listen.jump_back'),
              ),
              Tooltip(
                message: s.playing
                    ? context.tr('app.listen.pause')
                    : context.tr('app.listen.play'),
                child: GestureDetector(
                  onTap: kit.player.toggle,
                  child: Container(
                    width: 65,
                    height: 65,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: _cover.color,
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(color: Color(0x0D000000), blurRadius: 2),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!light)
                          const Positioned.fill(
                            child: ColoredBox(color: Color(0x33FFFFFF)),
                          ),
                        if (s.buffering)
                          const SizedBox.square(
                            dimension: 32,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: Colors.white,
                            ),
                          )
                        else
                          Icon(
                            s.playing ? Icons.pause : Icons.play_arrow,
                            size: 33.6,
                            color: light ? _playIcon : Colors.white,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              jump(
                Transform.flip(
                  flipX: true,
                  child: const Icon(Icons.replay, size: 38.4, color: _fg),
                ),
                prefs.jumpForward,
                () => kit.player.jump(prefs.jumpForward.toDouble()),
                context.tr('app.listen.jump_forward'),
              ),
              chapterButton(
                Icons.last_page,
                context.tr('app.listen.next_chapter'),
                hasNext,
                () => kit.player.skipChapter(1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomRow(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final sleep = s.sleepRemaining;
    final sleeping = sleep != null || s.sleepEndOfChapter;
    Widget cell(Widget child, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(height: 32, child: Center(child: child)),
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 414),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              cell(
                Icon(
                  !kit.player.bookmarks.any((b) => b.itemId == s.itemId)
                      ? Icons.bookmark_border
                      : Icons.bookmark,
                  size: 30,
                  color: _fgMuted,
                ),
                context.tr('app.listen.your_bookmarks'),
                () => showBookmarksSheet(context, kit),
              ),
              cell(
                Text(
                  speedLabel(s.speed),
                  style: const TextStyle(
                    fontFamily: _mono,
                    fontSize: 21.6,
                    color: _fgMuted,
                  ),
                ),
                context.tr('app.listen.speed_title'),
                () => showSpeedSheet(context, kit),
              ),
              cell(
                sleeping
                    ? SizedBox(
                        height: 28,
                        child: Center(
                          child: Text(
                            s.sleepEndOfChapter && sleep == null
                                ? context.tr('app.listen.sleep_chapter_short')
                                : sleep! > 91
                                ? '${(sleep / 60).ceil()}m'
                                : '${sleep}s',
                            style: const TextStyle(
                              fontFamily: _mono,
                              fontSize: 20,
                              color: _success,
                            ),
                          ),
                        ),
                      )
                    : const CustomPaint(size: Size(28, 28), painter: _Moon()),
                context.tr('app.listen.sleep_title'),
                () => showSleepSheet(context, kit),
              ),
              cell(
                Opacity(
                  opacity: s.hasChapters ? 0.75 : 0.1,
                  child: const Icon(
                    Icons.format_list_bulleted,
                    size: 30,
                    color: _fg,
                  ),
                ),
                context.tr('app.listen.chapters'),
                s.hasChapters ? () => showChaptersSheet(context, kit) : () {},
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A cover in the box that app gives it: its own colour blurred behind, the picture whole in front.
class _CoverBox extends StatelessWidget {
  const _CoverBox({
    required this.url,
    required this.radius,
    this.contain = false,
  });

  final String url;
  final double radius;
  final bool contain;

  @override
  Widget build(BuildContext context) {
    final placeholder = const ColoredBox(color: Color(0xFF2E2F2F));
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isEmpty
          ? placeholder
          : Stack(
              fit: StackFit.expand,
              children: [
                ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
                ),
                Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ],
            ),
    );
  }
}

/// The moon of the sleep timer: the outline icon that app uses (heroicons "moon"), 2 wide on a 24 grid.
class _Moon extends CustomPainter {
  const _Moon();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final path = Path()
      ..moveTo(20.354 * k, 15.354 * k)
      ..arcToPoint(Offset(8.646 * k, 3.646 * k), radius: Radius.circular(9 * k))
      ..arcToPoint(
        Offset(12 * k, 21 * k),
        radius: Radius.circular(9.003 * k),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(20.354 * k, 15.354 * k),
        radius: Radius.circular(9.003 * k),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _fgMuted,
    );
  }

  @override
  bool shouldRepaint(_Moon old) => false;
}
