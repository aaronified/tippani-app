import 'package:flutter/material.dart';

import '../../listen/listen_kit.dart';
import '../../theme/elevation.dart';
import '../../widgets/large_text.dart';
import '../../widgets/message_bar.dart';
import 'mini_player.dart';

/// The page, with the mini player at the foot of it. The page ends where the player starts, so a list scrolls to its last
/// row clear above the player and a button sits above it (ADR-0081); nothing is hidden behind the player. A row passing
/// the page's end fades out there, as it does under the tabs, rather than being cut by a line (ADR-0130). A message
/// stands over the player and the page ends above the message in the same way (ADR-0141).
class FloatingPlayer extends StatefulWidget {
  const FloatingPlayer({
    super.key,
    required this.kit,
    this.height,
    required this.child,
  });

  final ListenKit? kit;

  /// Told how tall the player is (0 with no book loaded), for what has to stand above it.
  final ValueNotifier<double>? height;
  final Widget child;

  @override
  State<FloatingPlayer> createState() => _FloatingPlayerState();
}

class _FloatingPlayerState extends State<FloatingPlayer> {
  static const double _gap = 8;
  final _key = GlobalKey();

  /// Holds the page, so it keeps its place and its state as the fade over it comes and goes.
  final _page = GlobalKey();
  double _height = 0;

  /// The message's room at the last build, so the page moves for a message at once.
  double _message = 0;

  void _measure() {
    final h = _key.currentContext?.size?.height ?? 0;
    if (h == _height || !mounted) return;
    setState(() => _height = h);
    widget.height?.value = h;
  }

  /// The foot of [page] fading out, while there is a player under it. No mask at all without one: a mask is a layer of
  /// its own to draw on every frame.
  Widget _fading(bool fade, Widget page) => !fade
      ? page
      : ShaderMask(
          key: const ValueKey('fade-above-player'),
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final h = bounds.height;
            final from = h <= 0
                ? 0.0
                : (1 - Elevation.edgeEase / h).clamp(0.0, 1.0);
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.black, Colors.black, Colors.transparent],
              stops: [0, from, 1],
            ).createShader(bounds);
          },
          child: page,
        );

  /// The page with the tabs' height counted as view padding too: a screen's own floating button keeps clear of what the
  /// view reserves, so without it the button would sit behind the tabs.
  Widget _clearOfTabs(BuildContext context, Widget child) {
    final view = MediaQuery.viewPaddingOf(context);
    final lift = MediaQuery.paddingOf(context).bottom;
    // Always wrapped, and the same shape each time: the wrapper used to be left off while the keyboard stood, and a screen
    // under a widget that changes its parent loses its state, so opening the keyboard remounted the page, took the focus
    // off the search box and read the library again.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        viewPadding: view.copyWith(
          bottom: lift > view.bottom ? lift : view.bottom,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit;
    // without a player too: one that has moved beside the tabs (a phone turned on its side) leaves its room behind
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    // the tabs float over the page (the scaffold extends under them), and say how far up they reach
    final lift = MediaQuery.paddingOf(context).bottom;
    final message = MessageRoom.of(context);
    final cover = message > 0
        ? lift + _height + message
        : _height == 0
        ? 0.0
        : _height + _gap * 2 + lift;
    // at once for a message, as the padding the page gives up goes: by steps, a list at its end drops and then climbs
    final instant = message > 0 || _message > 0;
    _message = message;
    // the page is told the message's room is left, and a list at its end comes up with the page
    final page = HoldTheEnd(child: MessageRoom.taken(child: widget.child));
    return Stack(
      children: [
        // The page ends where the player starts (ADR-0081): one rule here, so every screen's list scrolls to its last row
        // clear above the player, and a floating button sits above it, whatever bottom padding a list sets for itself.
        // The page is no longer also told the space as a bar of the system's, which would count it twice.
        AnimatedPadding(
          key: const ValueKey('page-above-player'),
          duration: instant ? Duration.zero : const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: cover),
          child: _fading(
            _height > 0,
            KeyedSubtree(
              key: _page,
              // with the page already ending above the tabs, it is not also told to leave room for them; a message
              // with no player under it fades the foot by the same measure, without moving the page in the tree
              child: FadeOverTheMessage(
                fade: message > 0 && _height == 0,
                child: cover == 0
                    ? _clearOfTabs(context, page)
                    : MediaQuery.removePadding(
                        context: context,
                        removeBottom: true,
                        child: page,
                      ),
              ),
            ),
          ),
        ),
        if (kit != null)
          Positioned(
            // as far from the sides as the tabs under it
            left: 12,
            right: 12,
            bottom: _gap + lift,
            // Measured again whenever the player's size changes (a book starts, a book is closed, the text size changes), not
            // only when this widget is rebuilt: nothing rebuilds it when a book starts, so the page would never have learned
            // that the player is there.
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: KeyedSubtree(
                  key: _key,
                  child: HeldMiniPlayer(kit: kit),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The mini player as the shell draws it, over the tabs or beside them: a bar, and on a short phone at large text held
/// as the top bar is, so the page keeps some of the screen (ADR-0143).
class HeldMiniPlayer extends StatelessWidget {
  const HeldMiniPlayer({super.key, required this.kit, this.compact = false});

  final ListenKit kit;

  /// As [MiniPlayer.compact].
  final bool compact;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: isShortAtLargeText(context)
        ? barTextScale
        : double.infinity,
    child: MiniPlayer(kit: kit, compact: compact),
  );
}
