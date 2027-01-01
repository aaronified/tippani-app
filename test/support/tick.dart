import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Whether a tick, found by the name a screen reader says for it, is lit: filled with the accent, which is how a form
/// or a box that asks for a value says pressing it will keep something.
bool tickLit(WidgetTester tester, Finder tick) {
  final button = tester.widget<IconButton>(
    find.ancestor(of: tick, matching: find.byType(IconButton)).first,
  );
  return button.style?.backgroundColor?.resolve(const {}) ==
      Theme.of(tester.element(tick)).colorScheme.primary;
}
