import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// EVERY ROW THAT SCROLLS SIDEWAYS FADES WHERE IT HAS MORE (ADR-0118). A ratchet in the style of `icon_pack_test.dart`:
/// it reads the source, because a new screen's bare sideways row is a defect no test of an existing screen can find.
/// A sideways scroller is either an `EdgeFadeRow` or sits directly inside an `EdgeFade`; the exceptions are named here
/// with the reason each.
const _exempt = {
  // the implementation itself, which sits inside its own EdgeFade
  'lib/widgets/edge_fade_row.dart': 0,
  // a long title that drifts along by itself, under a fade of its own on both ends: words, not a row of controls
  'lib/screens/listen/abs_look.dart': 1,
};

void main() {
  test('no sideways scroller without the shared edge fade', () {
    final bare = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      final lines = f.readAsLinesSync();
      var found = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('scrollDirection: Axis.horizontal')) continue;
        final above = lines.sublist(i < 4 ? 0 : i - 4, i).join('\n');
        if (above.contains('EdgeFade(')) continue;
        found++;
        if (found > (_exempt[path] ?? 0)) bare.add('$path:${i + 1}');
      }
    }
    expect(bare, isEmpty, reason: 'wrap it in EdgeFade or use EdgeFadeRow');
  });
}
