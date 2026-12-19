import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// EVERY ADD BUTTON STANDS ON THE FLOATING SHADOW (ADR-0119). A ratchet in the style of `edge_fade_rule_test.dart`: it
/// reads the source, because a new screen's bare `FloatingActionButton` is a defect no test of an existing screen can
/// find. Material draws that button's shadow from its own elevation, which in dark is black on near-black and gone;
/// `FloatingButton` puts it on the tab bar's own box shadow and hairline instead.
const _home = 'lib/widgets/floating_button.dart';

void main() {
  test('no floating action button outside FloatingButton', () {
    final bare = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path == _home) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        if (RegExp(r'\bFloatingActionButton(\.\w+)?\(').hasMatch(line)) {
          bare.add('$path:${i + 1}');
        }
      }
    }
    expect(bare, isEmpty, reason: 'use FloatingButton');
  });
}
