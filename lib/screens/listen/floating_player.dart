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

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit;
    if (kit == null) return widget.child;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final cover = _height == 0 ? 0.0 : _height + _gap * 2;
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
          child: widget.child,
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: _gap,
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
