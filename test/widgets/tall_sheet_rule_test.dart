import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// EVERY SHEET THAT MAY GROW TO THE FULL HEIGHT KEEPS CLEAR OF THE STATUS BAR. `isScrollControlled: true` without
/// `useSafeArea: true` lets a long sheet put its title and handle under the clock, which no test of a short sheet on a
/// tall screen can see; so this reads the source.
void main() {
  test('every scroll-controlled bottom sheet uses the safe area', () {
    final bare = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final source = f.readAsStringSync();
      for (final call in RegExp(r'showModalBottomSheet\b').allMatches(source)) {
        final open = source.indexOf('(', call.end);
        var depth = 0, end = open;
        for (; end < source.length; end++) {
          if (source[end] == '(') depth++;
          if (source[end] == ')' && --depth == 0) break;
        }
        final body = source.substring(open, end);
        if (body.contains('isScrollControlled: true') &&
            !body.contains('useSafeArea: true')) {
          final line = '\n'.allMatches(source.substring(0, open)).length + 1;
          bare.add('${f.path}:$line');
        }
      }
    }
    expect(bare, isEmpty, reason: 'add useSafeArea: true');
  });
}
