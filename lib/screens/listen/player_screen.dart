import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/player_state.dart';
import '../../theme/tabler.dart';
import 'abs_cover.dart';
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

/// The full-screen player, laid out as the Audiobookshelf app's: the cover, the chapter and author, the bar,
/// the five controls and the bottom row of bookmark, speed, sleep timer and chapters.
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
        return Scaffold(
          body: SafeArea(
            child: GestureDetector(
              // a swipe down of more than 100 px closes it to the mini player
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 700) Navigator.of(context).pop();
              },
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: _body(context, s),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final cover = math.min(width - 64, 300.0);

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
    final wholeLeft = atSpeed(s.duration - pos, s.speed, scale: scale);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: context.tr('app.listen.collapse'),
                icon: const Icon(Ti.chevronDown),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(
                  _methodLabel(context, s.playMethod),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              IconButton(
                tooltip: context.tr('app.listen.player_settings'),
                icon: const Icon(Ti.dotsVertical),
                onPressed: () => showPlayerSettingsSheet(context, kit),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Stack(
            alignment: Alignment.topRight,
            children: [
              AbsCover(
                uri: s.coverUrl.isEmpty ? null : Uri.tryParse(s.coverUrl),
                size: cover,
                radius: 16,
              ),
              if (s.syncFailed)
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
                  tooltip: context.tr('app.listen.sync_failed_title'),
                  icon: const Icon(Ti.alertCircle),
                  onPressed: () => showDialog<void>(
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
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            ch?.title.isNotEmpty == true ? ch!.title : s.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (s.author.isNotEmpty)
            Text(
              s.author,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          const SizedBox(height: 16),
          if (prefs.totalTrack && prefs.chapterTrack && s.duration > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value: (pos / s.duration).clamp(0.0, 1.0),
                    minHeight: 3,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        clock(atSpeed(pos, s.speed, scale: scale)),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Text(
                        '-${clock(wholeLeft)}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Slider(
            value: inBar.toDouble(),
            max: barLength <= 0 ? 1.0 : barLength,
            onChanged: barLength <= 0 ? null : (v) => setState(() => _drag = v),
            // the book moves on release, not while dragging
            onChangeEnd: (v) {
              setState(() => _drag = null);
              kit.player.seek(barStart + v);
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [Text(clock(elapsed)), Text('-${clock(remaining)}')],
          ),
          const SizedBox(height: 8),
          _controls(context, s),
          const SizedBox(height: 16),
          _bottomRow(context, s),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final prefs = kit.prefs;
    final hasCh = s.hasChapters;
    Widget jump(IconData icon, int seconds, VoidCallback onTap, String tip) =>
        InkResponse(
          onTap: onTap,
          radius: 32,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(message: tip, child: Icon(icon, size: 32)),
                Text(
                  jumpLabel(seconds),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          iconSize: 32,
          tooltip: context.tr('app.listen.previous_chapter'),
          onPressed: hasCh ? () => kit.player.skipChapter(-1) : null,
          icon: const Icon(Icons.skip_previous),
        ),
        jump(
          Icons.replay,
          prefs.jumpBack,
          () => kit.player.jump(-prefs.jumpBack.toDouble()),
          context.tr('app.listen.jump_back'),
        ),
        SizedBox.square(
          dimension: 72,
          child: s.buffering
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                )
              : IconButton.filled(
                  iconSize: 40,
                  tooltip: s.playing
                      ? context.tr('app.listen.pause')
                      : context.tr('app.listen.play'),
                  onPressed: kit.player.toggle,
                  icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
                ),
        ),
        jump(
          Icons.refresh,
          prefs.jumpForward,
          () => kit.player.jump(prefs.jumpForward.toDouble()),
          context.tr('app.listen.jump_forward'),
        ),
        IconButton(
          iconSize: 32,
          tooltip: context.tr('app.listen.next_chapter'),
          onPressed: hasCh ? () => kit.player.skipChapter(1) : null,
          icon: const Icon(Icons.skip_next),
        ),
      ],
    );
  }

  Widget _bottomRow(BuildContext context, PlayerState s) {
    final kit = widget.kit;
    final scheme = Theme.of(context).colorScheme;
    final sleep = s.sleepRemaining;
    Widget cell(Widget child, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Padding(padding: const EdgeInsets.all(12), child: child),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        cell(
          Icon(Ti.bookmark, color: s.bookmarkedNow ? scheme.primary : null),
          context.tr('app.listen.your_bookmarks'),
          () => showBookmarksSheet(context, kit),
        ),
        cell(
          Text(
            speedLabel(s.speed),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          context.tr('app.listen.speed_title'),
          () => showSpeedSheet(context, kit),
        ),
        cell(
          sleep == null && !s.sleepEndOfChapter
              ? const Icon(Icons.bedtime_outlined)
              : Text(
                  s.sleepEndOfChapter && sleep == null
                      ? context.tr('app.listen.sleep_chapter_short')
                      : '${(sleep! / 60).ceil()}m',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Colors.green),
                ),
          context.tr('app.listen.sleep_title'),
          () => showSleepSheet(context, kit),
        ),
        cell(
          const Icon(Ti.list),
          context.tr('app.listen.chapters'),
          s.hasChapters ? () => showChaptersSheet(context, kit) : () {},
        ),
      ],
    );
  }
}
