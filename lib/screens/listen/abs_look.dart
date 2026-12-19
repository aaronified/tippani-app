import 'dart:async';

import 'package:flutter/material.dart';

/// The Audiobookshelf app's "black" theme, value for value (assets/tailwind.css in advplyr/audiobookshelf-app), which
/// the player and the mini player wear. The player does not take the phone's colours: it is that app's, as the
/// owner asked.
const absBlack = Color(0xFF000000);
const absFg = Color(0xFFE6EDF3);
const absFgMuted = Color(0xFF787E84);
const absTrackBase = Color(0x806B7280); // --color-track at 50%
const absTrackReady = Color(0xFF4B5563); // --color-track-buffered
const absTrackCursor = Color(0xFFE5E7EB);
const absSuccess = Color(0xFF4CAF50);
const absError = Color(0xFFFF5252); // --color-error
const absMono = 'monospace';

const absTime = TextStyle(fontFamily: absMono, fontSize: 12.8, color: absFg);

/// A bar as that app draws it: a rounded track, a stretch that is ready to play (the whole bar for a book on the
/// phone), and the played stretch in front. [thumb] adds the round cursor.
class AbsBar extends StatelessWidget {
  const AbsBar({
    super.key,
    required this.played,
    this.ready = 0,
    this.height = 6,
    this.thumb = false,
    this.cursor = absTrackCursor,
  });

  /// The played stretch and the round cursor.
  final Color cursor;

  /// 0 to 1.
  final double played;

  /// 0 to 1: how much is ready to play.
  final double ready;
  final double height;
  final bool thumb;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(height),
                  child: Stack(
                    children: [
                      const Positioned.fill(
                        child: ColoredBox(color: absTrackBase),
                      ),
                      if (ready > 0)
                        FractionallySizedBox(
                          // the full height: a box with no child is as tall as its smallest allowance, which is none
                          heightFactor: 1,
                          alignment: Alignment.centerLeft,
                          widthFactor: ready.clamp(0.0, 1.0),
                          child: const ColoredBox(color: absTrackReady),
                        ),
                      FractionallySizedBox(
                        heightFactor: 1,
                        alignment: Alignment.centerLeft,
                        widthFactor: played.clamp(0.0, 1.0),
                        child: ColoredBox(color: cursor),
                      ),
                    ],
                  ),
                ),
              ),
              if (thumb)
                Positioned(
                  left: (played.clamp(0.0, 1.0) * w - 7).clamp(
                    0.0,
                    w > 14 ? w - 14 : 0.0,
                  ),
                  top: (height - 14) / 2,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: cursor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One line of text that scrolls sideways when it is too long for its room, as that app's title does, and fades at
/// its ends. A line that fits just sits there.
class AbsMarquee extends StatefulWidget {
  const AbsMarquee({
    super.key,
    required this.text,
    required this.style,
    this.center = true,
  });

  final String text;
  final TextStyle style;
  final bool center;

  @override
  State<AbsMarquee> createState() => _AbsMarqueeState();
}

class _AbsMarqueeState extends State<AbsMarquee> {
  final _scroll = ScrollController();
  Timer? _timer;
  bool _running = false;

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Waits, scrolls to the end at a steady pace, waits, and starts again from the left.
  void _start() {
    if (_running) return;
    _running = true;
    _timer = Timer(const Duration(seconds: 1), _go);
  }

  Future<void> _go() async {
    if (!mounted || !_scroll.hasClients) {
      _running = false;
      return;
    }
    final end = _scroll.position.maxScrollExtent;
    if (end <= 0) {
      _running = false;
      return;
    }
    await _scroll.animateTo(
      end,
      duration: Duration(milliseconds: (end / 40 * 1000).round()),
      curve: Curves.linear,
    );
    if (!mounted) return;
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _timer = Timer(const Duration(seconds: 1), _go);
    });
  }

  @override
  void didUpdateWidget(AbsMarquee old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _timer?.cancel();
      _running = false;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          // measured at the size it is drawn, or a title that fits at 100% is cut, unscrolled, at 150%
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final fits = painter.width <= box.maxWidth;
        if (fits) {
          return Align(
            alignment: widget.center ? Alignment.center : Alignment.centerLeft,
            child: Text(widget.text, maxLines: 1, style: widget.style),
          );
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _start();
        });
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            colors: [
              Color(0x00FFFFFF),
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: [0, 0.04, 0.96, 1],
          ).createShader(r),
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              style: widget.style,
            ),
          ),
        );
      },
    );
  }
}
