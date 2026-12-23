import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../library/filing.dart';

export '../library/filing.dart';

/// The second "#" stop, at the rail's foot: names in other scripts sort after Z, where digits and marks sort before A,
/// and each "#" leads to its own.
const railEnd = '#end';

/// The stops a rail can have, "#" at the head.
const railStops = [
  '#', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
];

/// The stops of the rail for a list that has [present] under them, in the order the list runs: "#", the alphabet, and
/// the foot's "#" where the list has one. The head's "#" is left out only when the foot's is the one that has names.
List<String> railStopsFor(Set<String> present) => [
  if (present.contains('#') || !present.contains(railEnd)) '#',
  ...railStops.skip(1),
  if (present.contains(railEnd)) railEnd,
];

/// For each stop, the index of the first of [keys] that files under it (the stops nothing files under are absent).
/// A name under "#" that comes after a lettered one is under [railEnd].
Map<String, int> firstOfEach(Iterable<String> keys) {
  final out = <String, int>{};
  var i = 0;
  var lettered = false;
  for (final k in keys) {
    var stop = railLetter(k);
    if (stop != '#') {
      lettered = true;
    } else if (lettered) {
      stop = railEnd;
    }
    out.putIfAbsent(stop, () => i);
    i++;
  }
  return out;
}

/// One place on the rail: a stop's letter, or a dot (no [stop]) for the letters there is no room to print.
class _Mark {
  const _Mark(this.stop);
  final String? stop;
}

/// A strip of letters down the trailing edge of a long list. A touch or a drag on it calls [onJump] with the stop
/// under the finger, once for each stop crossed, so the list follows the thumb; a tap says [animate]. A stop that
/// nothing files under is drawn dim and passes the finger on to the nearest one that has something.
class AlphabetRail extends StatefulWidget {
  const AlphabetRail({
    super.key,
    required this.present,
    required this.onJump,
    this.onHold,
    this.width = 24,
  });

  /// The stops that have something under them.
  final Set<String> present;

  /// [animate] is true for a press without a drag.
  final void Function(String stop, {required bool animate}) onJump;

  /// Told when a finger starts dragging on the rail (true) and when it lifts (false).
  final ValueChanged<bool>? onHold;
  final double width;

  @override
  State<AlphabetRail> createState() => _AlphabetRailState();
}

class _AlphabetRailState extends State<AlphabetRail> {
  String? _held;
  double _h = 0;

  /// The stops a finger can reach: the whole rail where there is room to print it, else the ones that have something,
  /// printed or not.
  List<String> get _reach {
    final all = railStopsFor(widget.present);
    if (_h <= 0 || _h / all.length >= _least) return all;
    final used = [
      for (final s in all)
        if (widget.present.contains(s)) s,
    ];
    return used.isEmpty ? all : used;
  }

  /// What is printed: every stop [_reach] gives where each has [_least] of height, else as many as there is room for,
  /// spread from the first to the last, with a dot wherever letters are left out between two.
  List<_Mark> _marks(List<String> reach) {
    final n = reach.length;
    if (_h <= 0 || n * _least <= _h) return [for (final s in reach) _Mark(s)];
    final k = math.max(2, ((_h + _dot) / (_least + _dot)).floor());
    final out = <_Mark>[];
    var last = -1;
    for (var i = 0; i < k; i++) {
      final at = (i * (n - 1) / (k - 1)).round();
      if (at == last) continue;
      if (last >= 0 && at > last + 1) out.add(const _Mark(null));
      out.add(_Mark(reach[at]));
      last = at;
    }
    return out;
  }

  /// The least height of a printed letter, and the height of a dot, in logical pixels.
  static const double _least = 15, _dot = 7;

  /// A letter's size against its stop's; the reader's large text grows it only until it nearly fills the stop
  /// ([_most]), since letters that run into each other cannot be read or aimed at.
  static const double _letter = 0.8;

  /// The most of its stop a letter may fill at large text, leaving a sliver between one letter and the next.
  static const double _most = 0.9;

  /// The stop under [dy]. Where letters are left out, the finger between two printed ones is on the ones between.
  String _at(double dy) {
    final reach = _reach;
    final marks = _marks(reach);
    final total = marks.fold<double>(
      0,
      (t, m) => t + (m.stop == null ? _dot : _least),
    );
    // the middle of each printed letter, down the height it is drawn in
    final at = <(double, int)>[];
    var y = 0.0;
    for (final m in marks) {
      final h = (m.stop == null ? _dot : _least) * _h / total;
      if (m.stop != null) at.add((y + h / 2, reach.indexOf(m.stop!)));
      y += h;
    }
    if (marks.length == reach.length) {
      return reach[(dy / _h * reach.length).floor().clamp(0, reach.length - 1)];
    }
    if (dy <= at.first.$1) return reach[at.first.$2];
    for (var i = 1; i < at.length; i++) {
      final (y0, a) = at[i - 1];
      final (y1, b) = at[i];
      if (dy <= y1) return reach[(a + (b - a) * (dy - y0) / (y1 - y0)).round()];
    }
    return reach[at.last.$2];
  }

  /// The nearest stop to [stop] with something under it, looking down the alphabet first.
  String? _usable(String stop) {
    if (widget.present.isEmpty) return null;
    if (widget.present.contains(stop)) return stop;
    final all = railStopsFor(widget.present);
    final at = all.indexOf(stop);
    for (var d = 1; d < all.length; d++) {
      for (final i in [at + d, at - d]) {
        if (i >= 0 && i < all.length && widget.present.contains(all[i])) {
          return all[i];
        }
      }
    }
    return null;
  }

  static String _label(String stop) => stop == railEnd ? '#' : stop;

  void _touch(double dy, {required bool animate}) {
    final stop = _usable(_at(dy));
    if (stop == null || stop == _held && !animate) return;
    if (stop != _held) HapticFeedback.selectionClick();
    setState(() => _held = stop);
    widget.onJump(stop, animate: animate);
  }

  void _start(double dy) {
    widget.onHold?.call(true);
    _touch(dy, animate: false);
  }

  void _lift() {
    widget.onHold?.call(false);
    setState(() => _held = null);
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
        final marks = _marks(_reach);
        final total = marks.fold<double>(
          0,
          (t, m) => t + (m.stop == null ? _dot : _least),
        );
        final size = (_h / total * _least).clamp(10.0, 18.0);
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
                      _label(_held!),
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
                onVerticalDragStart: (d) => _start(d.localPosition.dy),
                onVerticalDragUpdate: (d) =>
                    _touch(d.localPosition.dy, animate: false),
                onVerticalDragEnd: (_) => _lift(),
                onVerticalDragCancel: _lift,
                child: Column(
                  children: [
                    for (final m in marks)
                      Expanded(
                        flex: (m.stop == null ? _dot : _least).round(),
                        child: Center(
                          child: m.stop == null
                              ? Container(
                                  key: const ValueKey('rail-gap'),
                                  width: 3,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurfaceVariant,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : _letterAt(context, m.stop!, size),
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

  Widget _letterAt(BuildContext context, String s, double size) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: _label(s),
      excludeSemantics: true,
      onTap: () {
        final u = _usable(s);
        if (u != null) widget.onJump(u, animate: true);
      },
      child: Text(
        _label(s),
        key: ValueKey('rail-$s'),
        textScaler: MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: _most / _letter),
        style: TextStyle(
          fontSize: size * _letter,
          height: 1,
          fontWeight: FontWeight.w600,
          color: widget.present.contains(s)
              ? scheme.primary
              : scheme.onSurfaceVariant.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}
