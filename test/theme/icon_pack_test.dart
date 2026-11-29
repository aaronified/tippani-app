import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every symbol comes from Tabler: no Material Icons in lib', () {
    final bad = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      for (final m in RegExp(r'\bIcons\.\w+').allMatches(text)) {
        bad.add('${f.path}: ${m.group(0)}');
      }
      if (text.contains('CupertinoIcons.')) {
        bad.add('${f.path}: CupertinoIcons');
      }
    }
    expect(bad, isEmpty);
  });
}
