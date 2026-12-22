import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/listen/abs_look.dart';

/// THE PLAYER'S BAR SHOWS HOW FAR IN YOU ARE. At 70% the lit stretch is seven tenths of the bar's width, from its left end,
/// and as tall as the bar: it was once drawn with no height, so the whole-book bar looked empty at chapter 18 of a book.
void main() {
  testWidgets('the played part is drawn from the left, to the fraction, '
      'and is as tall as the bar', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: AbsBar(played: 0.7, ready: 1, height: 4),
            ),
          ),
        ),
      ),
    );
    final lit = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == absTrackCursor,
    );
    final box = t.renderObject<RenderBox>(lit);
    expect(box.size, const Size(280, 4));
    expect(
      box.localToGlobal(Offset.zero).dx,
      t.getTopLeft(find.byType(AbsBar)).dx,
    );
  });
}
