import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// EVERY SEGMENTED BUTTON IS A `FittingSegments` (ADR-0142). A rule in the style of `edge_fade_rule_test.dart`: it reads
/// the source, because a new screen's bare `SegmentedButton` breaks a word at large text and no test of an existing
/// screen can find it.
void main() {
  test('no segmented button but the one that fits its words', () {
    final bare = <String>[];
    final made = RegExp(r'SegmentedButton(<[^>]*>)?\(');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path == 'lib/widgets/fitting_segments.dart') continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (made.hasMatch(lines[i])) bare.add('$path:${i + 1}');
      }
    }
    expect(bare, isEmpty, reason: 'use FittingSegments');
  });
}
