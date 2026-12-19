import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The Latin capital a name files under, 'A' to 'Z', or '#' for everything else: digits, punctuation and every other
/// script share the one section, so a library with Bengali and Greek titles has one more stop on the rail and not a
/// letter for each alphabet. A letter with a mark (É, Ü, Ñ) files under its base letter.
String railLetter(String name) {
  for (final r in name.trim().runes) {
    final c = String.fromCharCode(r);
    final u = c.toUpperCase();
    if (u.length == 1) {
      final k = u.codeUnitAt(0);
      if (k >= 0x41 && k <= 0x5A) return u;
      final base = _marked[u];
      if (base != null) return base;
      if (_isLetter(r)) return '#';
      // a leading quote, bracket or dash is skipped: it is not what the name is filed under
      continue;
    }
    if (c == 'ß') return 'S';
    if (_isLetter(r)) return '#';
  }
  return '#';
}

bool _isLetter(int r) =>
    String.fromCharCode(r).toLowerCase() !=
        String.fromCharCode(r).toUpperCase() ||
    (r >= 0x0980 && r <= 0x09FF) || // Bengali
    (r >= 0x0900 && r <= 0x097F) || // Devanagari
    (r >= 0x4E00 && r <= 0x9FFF) || // CJK
    (r >= 0x3040 && r <= 0x30FF) || // kana
    (r >= 0xAC00 && r <= 0xD7AF) || // Hangul
    (r >= 0x0600 && r <= 0x06FF) || // Arabic
    r >= 0x0030 && r <= 0x0039; // a digit is a name too

const _bases = {
  'A': 'ÀÁÂÃÄÅĀĂĄǍ',
  'C': 'ÇĆĈĊČ',
  'D': 'ĎĐ',
  'E': 'ÈÉÊËĒĔĖĘĚ',
  'G': 'ĜĞĠĢ',
  'H': 'ĤĦ',
  'I': 'ÌÍÎÏĨĪĬĮİ',
  'J': 'Ĵ',
  'K': 'Ķ',
  'L': 'ĹĻĽĿŁ',
  'N': 'ÑŃŅŇ',
  'O': 'ÒÓÔÕÖØŌŎŐ',
  'R': 'ŔŖŘ',
  'S': 'ŚŜŞŠȘ',
  'T': 'ŢŤŦȚ',
  'U': 'ÙÚÛÜŨŪŬŮŰŲ',
  'W': 'Ŵ',
  'Y': 'ÝŶŸ',
  'Z': 'ŹŻŽ',
};

final Map<String, String> _marked = {
  for (final e in _bases.entries)
    for (final ch in e.value.split('')) ch: e.key,
  'Æ': 'A',
  'Œ': 'O',
};

/// The stops of the rail, in order.
const railStops = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '#',
];

/// For each stop, the index of the first of [keys] that files under it (the stops nothing files under are absent).
Map<String, int> firstOfEach(Iterable<String> keys) {
  final out = <String, int>{};
  var i = 0;
  for (final k in keys) {
    out.putIfAbsent(railLetter(k), () => i);
    i++;
  }
  return out;
}

/// A strip of letters down the trailing edge of a long list. A touch or a drag on it calls [onJump] with the stop
/// under the finger, once for each stop crossed, so the list follows the thumb; a tap says [animate]. A stop that
/// nothing files under is drawn dim and passes the finger on to the nearest one that has something.
class AlphabetRail extends StatefulWidget {
  const AlphabetRail({
    super.key,
    required this.present,
    required this.onJump,
    this.width = 24,
  });

  /// The stops that have something under them.
  final Set<String> present;

  /// [animate] is true for a press without a drag.
  final void Function(String stop, {required bool animate}) onJump;
  final double width;

  @override
  State<AlphabetRail> createState() => _AlphabetRailState();
}

class _AlphabetRailState extends State<AlphabetRail> {
  String? _held;
  double _h = 0;

  /// Every stop when there is room for one of [_least] logical pixels each. On a short screen, the stops that have
  /// something under them, so no letter with titles is left off the rail; and every second (or third) of those when
  /// even they do not fit, so a phone held sideways still has a rail the thumb can hit.
  List<String> get _shown {
    if (_h <= 0 || _h / railStops.length >= _least) return railStops;
    final used = [
      for (final s in railStops)
        if (widget.present.contains(s)) s,
    ];
    if (used.isEmpty) return railStops;
    final step = math.max(1, (used.length * _least / _h).ceil());
    return [for (var i = 0; i < used.length; i += step) used[i]];
  }

  /// The least height of a stop, in logical pixels.
  static const double _least = 15;

  /// A letter's size against its stop's; the reader's large text grows it only until it nearly fills the stop
  /// ([_most]), since letters that run into each other cannot be read or aimed at.
  static const double _letter = 0.72;

  /// The most of its stop a letter may fill at large text, leaving a sliver between one letter and the next.
  static const double _most = 0.85;

  String _at(double dy) {
    final s = _shown;
    final i = (dy / _h * s.length).floor().clamp(0, s.length - 1);
    return s[i];
  }

  /// The nearest stop to [stop] with something under it, looking down the alphabet first.
  String? _usable(String stop) {
    if (widget.present.isEmpty) return null;
    if (widget.present.contains(stop)) return stop;
    final at = railStops.indexOf(stop);
    for (var d = 1; d < railStops.length; d++) {
      for (final i in [at + d, at - d]) {
        if (i >= 0 &&
            i < railStops.length &&
            widget.present.contains(railStops[i])) {
          return railStops[i];
        }
      }
    }
    return null;
  }

  void _touch(double dy, {required bool animate}) {
    final stop = _usable(_at(dy));
    if (stop == null || stop == _held && !animate) return;
    if (stop != _held) HapticFeedback.selectionClick();
    setState(() => _held = stop);
    widget.onJump(stop, animate: animate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        _h = box.maxHeight;
        // too short a strip for two letters is no rail at all
        if (_h < 2 * _least) return const SizedBox.shrink();
        final stops = _shown;
        final size = (_h / stops.length).clamp(10.0, 18.0);
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerRight,
          children: [
            if (_held != null)
              Positioned(
                right: widget.width + 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Container(
                    key: const ValueKey('rail-bubble'),
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Text(
                      _held!,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: widget.width,
              child: GestureDetector(
                key: const ValueKey('alphabet-rail'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  _touch(d.localPosition.dy, animate: true);
                  setState(() => _held = null);
                },
                onVerticalDragStart: (d) =>
                    _touch(d.localPosition.dy, animate: false),
                onVerticalDragUpdate: (d) =>
                    _touch(d.localPosition.dy, animate: false),
                onVerticalDragEnd: (_) => setState(() => _held = null),
                onVerticalDragCancel: () => setState(() => _held = null),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final s in stops)
                      Semantics(
                        button: true,
                        label: s,
                        excludeSemantics: true,
                        onTap: () {
                          final u = _usable(s);
                          if (u != null) widget.onJump(u, animate: true);
                        },
                        child: Text(
                          s,
                          key: ValueKey('rail-$s'),
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: _most / _letter),
                          style: TextStyle(
                            fontSize: size * _letter,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            color: widget.present.contains(s)
                                ? scheme.primary
                                : scheme.onSurfaceVariant.withValues(
                                    alpha: 0.4,
                                  ),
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
    );
  }
}
