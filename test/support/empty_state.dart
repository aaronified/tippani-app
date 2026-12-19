import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's one picture of "nothing here": a glyph over a title, and the hint under it, all on the middle line of
/// the page. A reader who has met it on one screen knows it on the next; a line of plain words at the top-left reads
/// as a different thing, or as a screen that failed to draw.
void expectEmptyState(WidgetTester t, String title, {String? hint}) {
  final words = find.text(title);
  expect(words, findsOneWidget, reason: title);
  final at = t.getRect(words);
  final middle = t.view.physicalSize.width / t.view.devicePixelRatio / 2;
  expect(
    (at.center.dx - middle).abs(),
    lessThan(1),
    reason: '"$title" is on the middle line of the page',
  );
  final glyphs = [
    for (final e in find.byType(Icon).evaluate())
      if (t.getRect(find.byWidget(e.widget)) case final g
          when g.bottom <= at.top &&
              at.top - g.bottom < 80 &&
              (g.center.dx - middle).abs() < 1)
        g,
  ];
  expect(glyphs, isNotEmpty, reason: 'a glyph over "$title"');
  if (hint != null) {
    final under = t.getRect(find.text(hint));
    expect(under.top, greaterThanOrEqualTo(at.bottom), reason: hint);
    expect((under.center.dx - middle).abs(), lessThan(1), reason: hint);
  }
}
