import 'package:flutter/material.dart';

import '../../listen/listen_kit.dart';
import 'mini_player.dart';

/// The page, with the mini player at the foot of it. The page ends where the player starts, so a list scrolls to its last
/// row clear above the player and a button sits above it (ADR-0081); nothing is hidden behind the player.
class FloatingPlayer extends StatefulWidget {
  const FloatingPlayer({super.key, required this.kit, required this.child});

  final ListenKit? kit;
  final Widget child;

  @override
  State<FloatingPlayer> createState() => _FloatingPlayerState();
}

class _FloatingPlayerState extends State<FloatingPlayer> {
  static const double _gap = 8;
  final _key = GlobalKey();
  double _height = 0;

  void _measure() {
    final h = _key.currentContext?.size?.height ?? 0;
    if (h != _height && mounted) setState(() => _height = h);
  }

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
    if (kit == null) return _clearOfTabs(context, widget.child);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    // the tabs float over the page (the scaffold extends under them), and say how far up they reach
    final lift = MediaQuery.paddingOf(context).bottom;
    final cover = _height == 0 ? 0.0 : _height + _gap * 2 + lift;
    return Stack(
      children: [
        // The page ends where the player starts (ADR-0081): one rule here, so every screen's list scrolls to its last row
        // clear above the player, and a floating button sits above it, whatever bottom padding a list sets for itself.
        // The page is no longer also told the space as a bar of the system's, which would count it twice.
        AnimatedPadding(
          key: const ValueKey('page-above-player'),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: cover),
          // with the player up the page already ends above the tabs, so it is not also told to leave room for them
          child: cover == 0
              ? _clearOfTabs(context, widget.child)
              : MediaQuery.removePadding(
                  context: context,
                  removeBottom: true,
                  child: widget.child,
                ),
        ),
        Positioned(
          left: 16,
          right: 16,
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
                child: MiniPlayer(kit: kit),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
