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
import '../../widgets/edge_fade_row.dart';
import '../../widgets/message_bar.dart';
import '../../theme/elevation.dart';

/// Opens the full-screen player over whatever is showing.
Future<void> openPlayer(BuildContext context, ListenKit kit) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PlayerScreen(kit: kit),
      ),
    );

/// The full-screen player, after the Audiobookshelf app's, in its black theme: a black screen, the square cover with
/// the title and author under it (and what went wrong, when something did), the whole-book bar when both bars are on,
/// the chapter bar with its times above it, the five controls (the play button takes the cover's average colour) and
/// the row of bookmark, speed, sleep timer and chapters on the same five columns (ADR-0130).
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
            body: AboveTheMessage(
              child: GestureDetector(
                // a swipe down of more than 100 px closes it to the mini player
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) > 700) {
                    Navigator.of(context).pop();
                  }
                },
                child: SafeArea(child: _screen(context, s)),
              ),
            ),
          ),
        );
      },
    );
  }

  /// A portrait screen shorter than this has to choose between the size of its buttons and its cover.
  static const double _short = 720, _mostOnShort = 1.5;

  /// The room for an error is kept while the cover still comes out this large beside it, and under [_noCover] a cover is
  /// a speck and is left out.
  static const double _leastCover = 120, _noCover = 40;

  /// The screen as one flow from the top row down, so nothing sits on anything else at any text size: the cover takes
  /// the room the words and controls below it leave. A landscape screen puts the cover on the left, what went wrong under
  /// it, and the rest on the right. Nothing is drawn smaller than the reader's text size; what does not fit scrolls.
  Widget _screen(BuildContext context, PlayerState s) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final landscape = w > h;
        // the title and author are sized as that app sizes them, by the cover it would draw on this screen
        final theirs = math.max(math.min(w - 20, h - 400), 60.0);
        final titleSize = landscape
            ? 19.2
            : (theirs / 260 * 20).clamp(12.8, 20.8);
        final authorSize = landscape
            ? 16.0
            : (theirs / 260 * 16).clamp(9.6, 16.0);
        final title = _title(context, s, titleSize);
        final author = _author(s, authorSize);
        final prefs = widget.kit.prefs;
        final lower = <Widget>[
          // the whole-book bar, when both bars are on
          if (prefs.totalTrack && prefs.chapterTrack && s.duration > 0)
            _totalBar(s),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _chapterBar(context, s),
          ),
          const SizedBox(height: 4),
          // on a short portrait screen the two rows of buttons stop growing at [_mostOnShort], as the tab bar's do
          // (ADR-0127): at twice the size they left the cover no room
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: !landscape && h < _short
                ? _mostOnShort
                : double.infinity,
            child: Builder(
              builder: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _controls(context, s),
                  const SizedBox(height: 8),
                  _bottomRow(context, s),
                ],
              ),
            ),
          ),
        ];
        final problem = _problem(context, s);

        if (landscape) {
          // halves, unless the five buttons need more than half to be drawn at the reader's size
          final glyph = MediaQuery.textScalerOf(context)
              .scale(IconSizes.feature);
          final needed = math.max(48.0, glyph) * (4 * _side + _middle) / _side;
          final right = math.max(w / 2, math.min(needed + 34, w * 0.6));
          return Column(
            children: [
              _topRow(context, s, above: 4),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        // what went wrong stays in sight here, where the right side may be scrolled
                        child: LayoutBuilder(
                          builder: (context, half) => Column(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 25),
                                  child: LayoutBuilder(
                                    builder: (context, left) =>
                                        left.biggest.shortestSide < _noCover
                                        ? const SizedBox.shrink()
                                        : _CoverBox(
                                            url: s.coverUrl,
                                            radius: 16,
                                            contain: true,
                                          ),
                                  ),
                                ),
                              ),
                              // it has its own margins, and no more: a long word needs the width
                              if (problem != null)
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: half.maxHeight,
                                  ),
                                  child: _scrolling(problem),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: right,
                      // held by its foot: the buttons are on the screen, and the title is a scroll above them
                      child: LayoutBuilder(
                        builder: (context, room) => _scrolling(
                          fromFoot: true,
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: room.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: title,
                                ),
                                author,
                                const SizedBox(height: 4),
                                ...lower,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return Column(
          children: [
            _topRow(context, s),
            Expanded(
              child: LayoutBuilder(
                builder: (context, room) {
                  final scaler = MediaQuery.textScalerOf(context);
                  final words =
                      12 +
                      scaler.scale(titleSize) * 1.5 +
                      (s.author.isEmpty ? 0 : scaler.scale(authorSize) * 1.2);
                  double sideBeside(double slot) => math.max(
                    0.0,
                    math.min(w - 20, room.maxHeight - words - slot - 8),
                  );
                  // room for the tallest thing that can go wrong is kept whether or not anything has, so the cover and
                  // the title do not move when an error comes or goes; where that would cost the cover too much, the
                  // room is taken only while there is something to say
                  final tallest = [
                    null,
                    ...PlayerError.values,
                  ].map((e) => _problemHeight(context, w, e)).reduce(math.max);
                  final slot = sideBeside(tallest) >= _leastCover
                      ? tallest
                      : problem == null
                      ? 0.0
                      : _problemHeight(context, w, s.error);
                  var side = sideBeside(slot);
                  if (side < _noCover) side = 0;
                  final top = math.max(
                    0.0,
                    (room.maxHeight - words - slot - side) / 2,
                  );
                  // it scrolls only where the words alone are taller than the room, and then shows their end, which is
                  // what went wrong and Try again
                  return _scrolling(
                    fromFoot: true,
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: room.maxHeight),
                      child: Column(
                        children: [
                          SizedBox(height: top),
                          SizedBox.square(
                            key: const ValueKey('player-cover'),
                            dimension: side,
                            child: _CoverBox(url: s.coverUrl, radius: 16),
                          ),
                          if (side > 0) const SizedBox(height: 12),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: w * 0.1),
                            child: title,
                          ),
                          author,
                          ?problem,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            ...lower,
            SizedBox(height: h < _short ? 8 : 16),
          ],
        );
      },
    );
  }

  /// [child] scrolling up and down where it is taller than its room, with the app's fade where there is more. A child
  /// that fits takes no drag, so a swipe down still closes the player.
  Widget _scrolling(Widget child, {bool fromFoot = false}) => VerticalEdgeFade(
    child: SingleChildScrollView(
      primary: false,
      reverse: fromFoot,
      child: child,
    ),
  );

  TextPainter _problemPainter(BuildContext context, String words) =>
      TextPainter(
        text: TextSpan(
          text: words,
          style: DefaultTextStyle.of(context).style.merge(_problemStyle),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );

  /// Whether the longest of [words] fits a line beside the mark in [width].
  bool _wordsFitBeside(BuildContext context, double width, String words) {
    final icon = MediaQuery.textScalerOf(context).scale(IconSizes.inline);
    final painter = _problemPainter(context, words)..layout();
    return painter.minIntrinsicWidth <= width - icon - 6;
  }

  /// The height [_problem] takes for [error] (none: the sync that failed) across [width] at the reader's text size: its
  /// words on as many lines as they need, and Try again on a line of its own.
  double _problemHeight(
    BuildContext context,
    double width,
    PlayerError? error,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final icon = scaler.scale(IconSizes.inline);
    final words = _problemWords(context, error);
    final beside = _wordsFitBeside(context, width - 32, words);
    final text =
        (_problemPainter(context, words)..layout(
              maxWidth: math.max(0, width - 32 - (beside ? icon + 6 : 0)),
            ))
            .height
            .ceilToDouble();
    final line = (beside ? math.max(text, icon) : text + icon + 4) + 8;
    if (error == null) return math.max(48.0, line);
    if (error == PlayerError.unauthorised) return line;
    return line + math.max(48.0, scaler.scale(14) * 1.5 + 12);
  }

  String _problemWords(BuildContext context, PlayerError? error) =>
      switch (error) {
        PlayerError.unauthorised => context.tr('app.listen.error_unauthorised'),
        PlayerError.network => context.tr('app.listen.error_network'),
        PlayerError.server => context.tr('app.listen.error_server'),
        PlayerError.other => context.tr('app.listen.error_other'),
        null => context.tr('app.listen.sync_failed_title'),
      };

  static const _problemStyle = TextStyle(
    color: absFg,
    fontSize: 14,
    height: 1.2,
  );

  /// Collapse, method, more: one row, each on its middle line. There is as much on the left of the method's name as on
  /// its right, so it stands in the middle of the screen, over the cover and the play button.
  Widget _topRow(BuildContext context, PlayerState s, {double above = 16}) {
    final glyph = MediaQuery.textScalerOf(context).scale(IconSizes.feature);
    final width = math.max(48.0, glyph - 8);
    final height = math.max(48.0, glyph);
    Widget button(String key, IconData icon, String tip, VoidCallback onTap) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: SizedBox(
              key: ValueKey(key),
              width: width,
              height: height,
              child: Center(
                child: Icon(icon, size: IconSizes.feature, color: absFg),
              ),
            ),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, above, 16, 0),
      child: Row(
        children: [
          button(
            'player-collapse',
            Ti.chevronDown,
            context.tr('app.listen.collapse'),
            () => Navigator.of(context).pop(),
          ),
          if (_work case final workId?
              when ListenScope.of(context)?.openWork != null)
            button(
              'player-work',
              Ti.book,
              context.tr('app.listen.open_work'),
              () => _openWork(workId),
            )
          else
            SizedBox(width: width),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _methodLabel(context, s.playMethod).toUpperCase(),
                key: const ValueKey('player-method'),
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.5,
                  color: absFg.withValues(alpha: 0.75),
                ),
              ),
            ),
          ),
          // closing the player is a thing a reader does after every listen, so it sits on the player, not in its
          // settings; it stops and unloads the book, as the mini player's cross does
          button(
            'player-close',
            Ti.x,
            context.tr('app.listen.close_player'),
            widget.kit.player.close,
          ),
          button(
            'player-more',
            Ti.dotsVertical,
            context.tr('app.listen.player_settings'),
            () => showPlayerSettingsSheet(context, widget.kit),
          ),
        ],
      ),
    );
  }

  /// The book's title, under the cover; it scrolls when it is too long.
  Widget _title(BuildContext context, PlayerState s, double size) => SizedBox(
    // as tall as the line at the reader's text size, so a larger size is not cut at the top
    height: MediaQuery.textScalerOf(context).scale(size) * 1.5,
    child: AbsMarquee(
      key: const ValueKey('player-title'),
      // the book is what the reader came to; the chapter is named over its own bar
      text: s.title,
      style: TextStyle(color: absFg, fontSize: size, height: 1.5),
    ),
  );

  /// The author, under the title, in the line the title is in: several authors and narrators are longer than the
  /// screen, and scroll as the title does where they were cut with an ellipsis.
  Widget _author(PlayerState s, double size) => s.author.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Builder(
            builder: (context) => SizedBox(
              height: MediaQuery.textScalerOf(context).scale(size) * 1.2,
              child: AbsMarquee(
                key: const ValueKey('player-author'),
                text: s.author,
                style: TextStyle(
                  color: absFg.withValues(alpha: 0.75),
                  fontSize: size,
                  height: 1.2,
                ),
              ),
            ),
          ),
        );

  /// The whole book's times over its own thin bar.
  Widget _totalBar(PlayerState s) {
    final pos = widget.kit.player.position;
    final scale = widget.kit.prefs.scaleBySpeed;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(clock(atSpeed(pos, s.speed, scale: scale)), style: absTime),
              Text(
                remainingClock(
                  atSpeed(s.duration - pos, s.speed, scale: scale),
                ),
                style: absTime,
              ),
            ],
          ),
          const SizedBox(height: 4),
          AbsBar(
            played: (pos / s.duration).clamp(0.0, 1.0),
            ready: s.playMethod == 'local' ? 1 : 0,
            height: 4,
          ),
        ],
      ),
    );
  }

  /// What went wrong, said in words under the author, across the screen: the player's own error with a way to try
  /// again, or progress the server has not taken with its reason a tap away. A red mark on the cover said neither, and
  /// on a yellow cover it could hardly be seen.
  Widget? _problem(BuildContext context, PlayerState s) {
    final error = s.error;
    if (error == null && !s.syncFailed) return null;
    final words = _problemWords(context, error);
    // signing in again is done in Settings; trying again cannot mend it
    final retry = error != null && error != PlayerError.unauthorised;
    final line = Padding(
      key: const ValueKey('player-problem'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      // the words are whole: they take the lines they need, and Try again goes under them where it does not fit beside
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              const mark = Icon(
                Ti.alertCircle,
                size: IconSizes.inline,
                color: absError,
              );
              final text = Text(
                words,
                textAlign: TextAlign.center,
                // as wide as its longest line, so the mark stays beside words that wrap
                textWidthBasis: TextWidthBasis.longestLine,
                style: _problemStyle,
              );
              // beside the words, unless that would break one of them in two
              return _wordsFitBeside(context, box.maxWidth, words)
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        mark,
                        const SizedBox(width: 6),
                        Flexible(child: text),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [mark, const SizedBox(height: 4), text],
                    );
            },
          ),
          if (retry)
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
      ),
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
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('app.common.ok')),
              ),
            ],
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: line,
        ),
      ),
    );
  }

  Widget _chapterBar(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final local = s.playMethod == 'local';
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
    final elapsed = clock(atSpeed(inBar, s.speed, scale: scale));
    final remaining = remainingClock(
      atSpeed(barLength - inBar, s.speed, scale: scale),
    );
    final fraction = barLength <= 0 ? 0.0 : (inBar / barLength).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, box) {
        double toSeconds(double dx) =>
            (dx / box.maxWidth).clamp(0.0, 1.0) * barLength;
        final scaler = MediaQuery.textScalerOf(context);
        double widthOf(String text) => (TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(absTime),
          ),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout()).width.ceilToDouble();
        // both times are given the wider one's room, so the chapter's name is in the middle of the bar; never more
        // than half the line each, and a time wider than that is drawn smaller
        final side = math.min(
          math.max(widthOf(elapsed), widthOf(remaining)),
          (box.maxWidth - 16) / 2,
        );
        Widget time(String words, Alignment to) => SizedBox(
          width: side,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: to,
            child: Text(words, maxLines: 1, style: absTime),
          ),
        );
        final named = ch != null && ch.title.isNotEmpty;
        // where the times leave the name no room to be read, it has a line of its own over them
        final over = named && box.maxWidth - side * 2 - 16 < scaler.scale(80);
        final name = named
            ? SizedBox(
                height: scaler.scale(absTime.fontSize!) * 1.5,
                child: AbsMarquee(
                  key: const ValueKey('player-chapter'),
                  text: ch.title,
                  style: absTime.copyWith(color: absFg.withValues(alpha: 0.75)),
                ),
              )
            : null;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (over) name!,
            Row(
              children: [
                time(elapsed, Alignment.centerLeft),
                const SizedBox(width: 8),
                Expanded(
                  child: over
                      ? const SizedBox.shrink()
                      : name ?? const SizedBox.shrink(),
                ),
                const SizedBox(width: 8),
                time(remaining, Alignment.centerRight),
              ],
            ),
            // the bar is 6 high in the middle of a touch target of 28, which keeps it and its thumb clear of the times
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
          ],
        );
      },
    );
  }

  /// The five columns the transport and the row under it share; the middle one is wider, for the play disc.
  static const _side = 10, _middle = 13;

  Widget _grid(List<Widget> cells) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 414),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: cells,
        ),
      ),
    ),
  );

  Widget _controls(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final hasCh = s.hasChapters;
    final hasNext = hasCh && (s.chapterIndex + 1 < s.chapters.length);
    final busy = s.buffering;
    final scaler = MediaQuery.textScalerOf(context);
    final glyph = scaler.scale(IconSizes.feature);
    final label = scaler.scale(10) * 1.25;
    final disc = math.max(65.0, glyph + 16);
    // Every control sits in a box as tall as the play disc, its glyph on the box's middle line, so all five share one
    // centre line. The jump amount is written under the glyph without moving it.
    final rowHeight = math.max(disc, glyph + label * 2);
    // a column narrower than its control at very large text draws it smaller rather than over its neighbour
    Widget slot(String tip, VoidCallback? onTap, Widget child, [int? flex]) =>
        Expanded(
          flex: flex ?? _side,
          child: Tooltip(
            message: tip,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: SizedBox(
                height: rowHeight,
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              ),
            ),
          ),
        );
    Widget jump(Widget icon, int seconds, VoidCallback onTap, String tip) =>
        slot(
          tip,
          onTap,
          Opacity(
            opacity: busy ? 0.1 : 0.75,
            child: SizedBox(
              width: math.max(48.0, glyph),
              height: rowHeight,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  icon,
                  Positioned(
                    top: rowHeight / 2 + glyph / 2,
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
        );
    Widget chapterButton(IconData icon, String tip, bool on, VoidCallback f) =>
        slot(
          tip,
          on ? f : null,
          Opacity(
            opacity: on && !busy ? 0.75 : 0.1,
            child: Icon(icon, size: IconSizes.feature, color: absFg),
          ),
        );
    return _grid([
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
      slot(
        s.playing
            ? context.tr('app.listen.pause')
            : context.tr('app.listen.play'),
        kit.player.toggle,
        PlayDisc(
          colour: _cover,
          size: disc,
          icon: s.playing ? Ti.playerPauseFilled : Ti.playerPlayFilled,
          iconSize: IconSizes.feature,
          loading: s.buffering,
        ),
        _middle,
      ),
      jump(
        Transform.flip(
          flipX: true,
          child: const Icon(Ti.rotate, size: IconSizes.feature, color: absFg),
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
    ]);
  }

  /// Bookmarks, speed, sleep timer and chapters, each under a column of the transport; the play button's is left empty.
  /// A running timer says what is left under its moon, in the accent.
  Widget _bottomRow(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final sleep = s.sleepRemaining;
    final sleeping = sleep != null || s.sleepEndOfChapter;
    final scaler = MediaQuery.textScalerOf(context);
    final icon = scaler.scale(IconSizes.standard);
    // tall enough for the speed, which is the widest thing here, at the reader's text size
    final height = math.max(32.0, math.max(icon, scaler.scale(20) * 1.3));
    final labelHeight = scaler.scale(10) * 1.3;
    final ink = absFg.withValues(alpha: 0.85);
    final accent = absAccent(context);
    // whole minutes left, so 59:59 does not read as an hour that has not started
    String left(int seconds) => spanWords(
      context.tr,
      (seconds < 120 ? seconds : seconds - seconds % 60).toDouble(),
    );
    Widget cell(
      Widget child,
      String tip,
      VoidCallback onTap, {
      String? label,
    }) => Expanded(
      flex: _side,
      child: Tooltip(
        message: tip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // a speed wider than its column runs into the air beside it rather than being drawn smaller
              SizedBox(
                height: height,
                child: OverflowBox(maxWidth: double.infinity, child: child),
              ),
              // the room is kept with no timer running, so nothing moves when one starts
              SizedBox(
                height: labelHeight,
                child: label == null
                    ? null
                    // the columns beside it have nothing this low, so long words run into them
                    : OverflowBox(
                        maxWidth: double.infinity,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    return _grid([
      cell(
        Icon(
          !kit.player.bookmarks.any(
                (b) => b.itemId == s.itemId && b.covers(s.position),
              )
              ? Ti.bookmark
              : Ti.bookmarkFilled,
          size: IconSizes.standard,
          color: ink,
        ),
        context.tr('app.listen.your_bookmarks'),
        () => showBookmarksSheet(context, kit),
      ),
      cell(
        Text(
          speedLabel(s.speed),
          style: TextStyle(
            fontSize: 20,
            height: 1.3,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: ink,
          ),
        ),
        context.tr('app.listen.speed_title'),
        () => showSpeedSheet(context, kit),
      ),
      const Spacer(flex: _middle),
      cell(
        CustomPaint(
          size: Size.square(icon),
          painter: _Moon(sleeping ? accent : ink),
        ),
        context.tr('app.listen.sleep_title'),
        () => showSleepSheet(context, kit),
        label: !sleeping
            ? null
            : sleep == null
            ? context.tr('app.listen.sleep_chapter')
            : left(sleep),
      ),
      cell(
        Opacity(
          opacity: s.hasChapters ? 1 : 0.2,
          child: Icon(Ti.list, size: IconSizes.standard, color: ink),
        ),
        context.tr('app.listen.chapters'),
        s.hasChapters ? () => showChaptersSheet(context, kit) : () {},
      ),
    ]);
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
  const _Moon(this.color);

  final Color color;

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
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_Moon old) => old.color != color;
}
