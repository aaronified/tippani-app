import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import 'abs_cover.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import '../work_screen.dart' show workRouteName;
import '../../listen/player/player_state.dart';
import 'abs_look.dart';
import 'cover_color.dart';
import 'listen_format.dart';
import 'player_sheets.dart';
import '../../theme/tabler.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/elevation.dart';

/// Opens the full-screen player over whatever is showing.
Future<void> openPlayer(BuildContext context, ListenKit kit) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PlayerScreen(kit: kit),
      ),
    );

/// The full-screen player, laid out and sized as the Audiobookshelf app's, in its black theme: a black screen, the
/// square cover above the middle with the title and author under it, the whole-book bar when both bars are on, the
/// chapter bar with its times above it, the five controls (the play button takes the cover's average colour) and the
/// row of bookmark, speed, sleep timer and chapters.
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

  /// The work the playing book is linked to, when it is linked to one; read once per book.
  int? _work;
  String _workFor = '';

  void _findWork(String itemId, EditionStore? editions) {
    if (itemId == _workFor) return;
    _workFor = itemId;
    _work = null;
    editions?.byRemote('abs', itemId).then((e) {
      if (mounted && _workFor == itemId && e != null) {
        setState(() => _work = e.workId);
      }
    });
  }

  /// Closes the player and shows the book's page. Playback goes on under the mini player. When the page under the
  /// player already is this work, the player only closes, so Back does not lead through the same page twice.
  void _openWork(int workId) {
    final open = ListenScope.of(context)?.openWork;
    final nav = Navigator.of(context);
    final me = ModalRoute.of(context);
    String? under;
    nav.popUntil((r) {
      if (r == me) return false;
      under = r.settings.name;
      return true;
    });
    if (under == workRouteName(workId)) return;
    open?.call(nav.context, workId);
  }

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
        _findWork(s.itemId, ListenScope.of(context)?.editions);
        // the player is black in either theme, so the phone's clock and battery are drawn light over it
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light.copyWith(
            systemNavigationBarColor: absBlack,
            systemNavigationBarIconBrightness: Brightness.light,
          ),
          child: Scaffold(
            backgroundColor: absBlack,
            body: GestureDetector(
              // a swipe down of more than 100 px closes it to the mini player
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 700) Navigator.of(context).pop();
              },
              child: SafeArea(child: _screen(context, s)),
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
        // the cover: that app's fullscreenBookCoverWidth for a square cover; audiobook covers are square here,
        // while the library and the work pages keep the book's own shape
        double coverW;
        if (!landscape) {
          coverW = w - 20;
          if (coverW > h - 400) coverW = h - 400;
        } else {
          coverW = 260 * ((h - 200) / 651);
        }
        coverW = math.max(coverW, 60);
        final coverH = coverW;
        final x0 = landscape ? w / 2 : 0.0;
        final colW = landscape ? w / 2 : w;
        final prefs = widget.kit.prefs;
        final local = s.playMethod == 'local';

        final pad = math.max(0.0, (260 - coverH) / 260 * 40);
        final titleSize = landscape
            ? 19.2
            : (coverH / 260 * 20).clamp(12.8, 20.8);
        final authorSize = landscape
            ? 16.0
            : (coverH / 260 * 16).clamp(9.6, 16.0);
        final pos = widget.kit.player.position;

        return Stack(
          children: [
            // collapse, method, more: one row, each on its middle line
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              height: 48,
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                    child: Tooltip(
                      message: context.tr('app.listen.collapse'),
                      child: const SizedBox(
                        key: ValueKey('player-collapse'),
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Icon(
                            Ti.chevronDown,
                            size: IconSizes.feature,
                            color: absFg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _methodLabel(context, s.playMethod).toUpperCase(),
                      key: const ValueKey('player-method'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.5,
                        color: absFg.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                  if (_work case final workId?
                      when ListenScope.of(context)?.openWork != null)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openWork(workId),
                      child: Tooltip(
                        message: context.tr('app.listen.open_work'),
                        child: const SizedBox(
                          key: ValueKey('player-work'),
                          width: 48,
                          height: 48,
                          child: Center(
                            child: Icon(
                              Ti.book,
                              size: IconSizes.feature,
                              color: absFg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // closing the player is a thing a reader does after every listen, so it sits on the player, not
                  // in its settings; it stops and unloads the book, as the mini player's cross does
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.kit.player.close,
                    child: Tooltip(
                      message: context.tr('app.listen.close_player'),
                      child: const SizedBox(
                        key: ValueKey('player-close'),
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Icon(
                            Ti.x,
                            size: IconSizes.feature,
                            color: absFg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => showPlayerSettingsSheet(context, widget.kit),
                    child: Tooltip(
                      message: context.tr('app.listen.player_settings'),
                      child: const SizedBox(
                        key: ValueKey('player-more'),
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Icon(
                            Ti.dotsVertical,
                            size: IconSizes.feature,
                            color: absFg,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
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
            // the book's title and author, under the cover; the title scrolls when it is too long
            Positioned(
              left: landscape ? x0 : w * 0.1,
              width: landscape ? colW : w * 0.8,
              bottom: h / 2 - coverH / 2 + 50 + pad,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    // as tall as the line at the reader's text size, so a larger size is not cut at the top
                    height:
                        MediaQuery.textScalerOf(context).scale(titleSize) * 1.5,
                    child: AbsMarquee(
                      key: const ValueKey('player-title'),
                      // the book is what the reader came to; the chapter is named over its own bar
                      text: s.title,
                      style: TextStyle(
                        color: absFg,
                        fontSize: titleSize,
                        height: 1.5,
                      ),
                    ),
                  ),
                  if (_problem(context, s) case final problem?)
                    problem
                  else if (s.author.isNotEmpty)
                    Text(
                      s.author,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: absFg.withValues(alpha: 0.75),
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            clock(
                              atSpeed(pos, s.speed, scale: prefs.scaleBySpeed),
                            ),
                            style: absTime,
                          ),
                          Text(
                            '-${clock(atSpeed(s.duration - pos, s.speed, scale: prefs.scaleBySpeed))}',
                            style: absTime,
                          ),
                        ],
                      ),
                      AbsBar(
                        played: (pos / s.duration).clamp(0.0, 1.0),
                        ready: local ? 1 : 0,
                        height: 4,
                      ),
                    ],
                  ),
                ),
              ),
            // the lower block: the chapter bar at its top
            Positioned(
              left: x0,
              width: colW,
              bottom: 0,
              height: 200,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: _chapterBar(context, s, local),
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

  /// What went wrong, said in words in the author's place under the title, where the eye already is: the player's
  /// own error with a way to try again, or progress the server has not taken with its reason a tap away. A red mark on
  /// the cover said neither, and on a yellow cover it could hardly be seen.
  Widget? _problem(BuildContext context, PlayerState s) {
    final error = s.error;
    if (error == null && !s.syncFailed) return null;
    final words = switch (error) {
      PlayerError.unauthorised => context.tr('app.listen.error_unauthorised'),
      PlayerError.network => context.tr('app.listen.error_network'),
      PlayerError.server => context.tr('app.listen.error_server'),
      PlayerError.other => context.tr('app.listen.error_other'),
      null => context.tr('app.listen.sync_failed_title'),
    };
    // signing in again is done in Settings; trying again cannot mend it
    final retry = error != null && error != PlayerError.unauthorised;
    final line = Row(
      key: const ValueKey('player-problem'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Ti.alertCircle, size: IconSizes.inline, color: absError),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            words,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: absFg, fontSize: 14, height: 1.2),
          ),
        ),
        if (retry) ...[
          const SizedBox(width: 4),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: absFg,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: widget.kit.player.resume,
            child: Text(context.tr('app.listen.try_again')),
          ),
        ],
      ],
    );
    if (error != null) return line;
    return Tooltip(
      message: context.tr('app.listen.sync_failed_title'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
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
        child: SizedBox(height: 40, child: line),
      ),
    );
  }

  Widget _chapterBar(BuildContext context, PlayerState s, bool local) {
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
    return Align(
      alignment: Alignment.topCenter,
      child: LayoutBuilder(
        builder: (context, box) {
          double toSeconds(double dx) =>
              (dx / box.maxWidth).clamp(0.0, 1.0) * barLength;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(clock(elapsed), style: absTime),
                  // the chapter playing, between its two times; it scrolls when it is too long for the room
                  if (ch != null && ch.title.isNotEmpty)
                    Expanded(
                      child: AbsMarquee(
                        key: const ValueKey('player-chapter'),
                        text: ch.title,
                        style: TextStyle(
                          color: absFg.withValues(alpha: 0.75),
                          fontSize: absTime.fontSize,
                        ),
                      ),
                    ),
                  Text('-${clock(remaining)}', style: absTime),
                ],
              ),
              // the bar is 6 high and sits right under the times; its touch target is the 28 the thumb has in
              // that app, which reaches 11 above and below it
              Transform.translate(
                offset: const Offset(0, -11),
                child: GestureDetector(
                  key: const ValueKey('player-bar'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: barLength <= 0
                      ? null
                      : (d) => setState(
                          () => _drag = toSeconds(d.localPosition.dx),
                        ),
                  onHorizontalDragUpdate: barLength <= 0
                      ? null
                      : (d) => setState(
                          () => _drag = toSeconds(d.localPosition.dx),
                        ),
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
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: AbsBar(
                        played: fraction,
                        ready: local ? 1 : 0,
                        thumb: true,
                      ),
                    ),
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
    final hasNext = hasCh && (s.chapterIndex + 1 < s.chapters.length);
    final busy = s.buffering;
    // Every control sits in a box as tall as the play disc, its glyph on the box's middle line, so all five share one
    // centre line. The jump amount is written under the glyph without moving it.
    const rowHeight = 65.0;
    Widget jump(Widget icon, int seconds, VoidCallback onTap, String tip) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: Opacity(
              opacity: busy ? 0.1 : 0.75,
              child: SizedBox(
                width: 48,
                height: rowHeight,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    icon,
                    Positioned(
                      top: rowHeight / 2 + IconSizes.feature / 2,
                      child: Text(
                        jumpLabel(context.tr, seconds),
                        style: const TextStyle(
                          color: absFg,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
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
              child: SizedBox(
                width: 40,
                height: rowHeight,
                child: Center(
                  child: Icon(icon, size: IconSizes.feature, color: absFg),
                ),
              ),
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
                Ti.playerTrackPrev,
                context.tr('app.listen.previous_chapter'),
                hasCh,
                () => kit.player.skipChapter(-1),
              ),
              jump(
                const Icon(Ti.rotate, size: IconSizes.feature, color: absFg),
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
                  child: PlayDisc(
                    colour: _cover,
                    size: 65,
                    icon: s.playing
                        ? Ti.playerPauseFilled
                        : Ti.playerPlayFilled,
                    iconSize: IconSizes.feature,
                    loading: s.buffering,
                    margin: 16,
                  ),
                ),
              ),
              jump(
                Transform.flip(
                  flipX: true,
                  child: const Icon(
                    Ti.rotate,
                    size: IconSizes.feature,
                    color: absFg,
                  ),
                ),
                prefs.jumpForward,
                () => kit.player.jump(prefs.jumpForward.toDouble()),
                context.tr('app.listen.jump_forward'),
              ),
              chapterButton(
                Ti.playerTrackNext,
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
        // at least 32 high, and taller when the reader's text size makes the speed taller
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Center(heightFactor: 1, child: child),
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
              cell(
                Icon(
                  !kit.player.bookmarks.any(
                        (b) => b.itemId == s.itemId && b.covers(s.position),
                      )
                      ? Ti.bookmark
                      : Ti.bookmarkFilled,
                  size: IconSizes.standard,
                  color: absFgMuted,
                ),
                context.tr('app.listen.your_bookmarks'),
                () => showBookmarksSheet(context, kit),
              ),
              cell(
                Text(
                  speedLabel(s.speed),
                  style: const TextStyle(
                    fontFamily: absMono,
                    fontSize: 21.6,
                    color: absFgMuted,
                  ),
                ),
                context.tr('app.listen.speed_title'),
                () => showSpeedSheet(context, kit),
              ),
              cell(
                sleeping
                    ? SizedBox(
                        height: IconSizes.standard,
                        child: Center(
                          child: Text(
                            s.sleepEndOfChapter && sleep == null
                                ? context.tr('app.listen.sleep_chapter_short')
                                : spanWords(context.tr, sleep!.toDouble()),
                            style: const TextStyle(
                              fontFamily: absMono,
                              fontSize: 20,
                              color: absSuccess,
                            ),
                          ),
                        ),
                      )
                    : const CustomPaint(
                        size: Size(IconSizes.standard, IconSizes.standard),
                        painter: _Moon(),
                      ),
                context.tr('app.listen.sleep_title'),
                () => showSleepSheet(context, kit),
              ),
              cell(
                Opacity(
                  opacity: s.hasChapters ? 1 : 0.2,
                  child: const Icon(
                    Ti.list,
                    size: IconSizes.standard,
                    color: absFgMuted,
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

/// The play button as that app draws it: a disc in the cover's average colour, a 20% white wash on a dark one, the
/// icon white on a dark disc and black on a light one.
class PlayDisc extends StatelessWidget {
  const PlayDisc({
    super.key,
    required this.colour,
    required this.size,
    required this.icon,
    required this.iconSize,
    this.loading = false,
    this.margin = 0,
  });

  final CoverColor colour;
  final double size, iconSize, margin;
  final IconData icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      margin: EdgeInsets.symmetric(horizontal: margin),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colour.color,
        shape: BoxShape.circle,
        boxShadow: Elevation.boxShadowsOf(context),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!colour.isLight)
            const Positioned.fill(child: ColoredBox(color: Color(0x33FFFFFF))),
          if (loading)
            SizedBox.square(
              dimension: size / 2,
              child: const CircularProgressIndicator(
                strokeWidth: 3,
                color: Colors.white,
              ),
            )
          else
            Icon(
              icon,
              size: iconSize,
              color: colour.isLight ? absBlack : Colors.white,
            ),
        ],
      ),
    );
  }
}

/// A cover in its box: the picture fills the square, as that app draws it.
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isEmpty
          ? const ColoredBox(color: Color(0xFF1A1A1A))
          : coverImage(
              url,
              fit: contain ? BoxFit.contain : BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF1A1A1A)),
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
        ..color = absFgMuted,
    );
  }

  @override
  bool shouldRepaint(_Moon old) => false;
}
