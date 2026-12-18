// AN EDGE FADE MEANS IT SCROLLS (ADR-0118, after the server's `useEdgeScroll`): the Library's row of filter buttons
// fades where more of it is hidden, wears nothing when it all fits, and fades on the side it can still go toward, which
// in a right-to-left row is the left.
//
// This file knows Flutter's own `ShaderMaskLayer`, the layer a fade is drawn with, and the app's `EdgeMask`, whose two
// flags say which edge fades: whether a fade exists, and on which side, is the thing measured, and a picture of a row
// with no fade looks like a picture of a row that happens to end at the screen's edge.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

int _fades(WidgetTester tester) =>
    tester.layers.whereType<ShaderMaskLayer>().length;

Future<void> _dock(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: WorkFilterDock(
          catalogue: false,
          filters: WorkFilters.none,
          onOpen: (_, _) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _pill(int i) => SizedBox(width: 90, height: 40, child: Text('Pill $i'));

void main() {
  testWidgets('the Library filter buttons on a phone fade at the end', (
    tester,
  ) async {
    await _dock(tester, 320);
    expect(find.byKey(const ValueKey('works-filters')), findsOneWidget);
    expect(_fades(tester), 1);
    final mask = tester.widget<EdgeMask>(find.byType(EdgeMask));
    expect(mask.before, isFalse, reason: 'nothing behind the start');
    expect(mask.after, isTrue);
  });

  testWidgets('the same buttons with room for all of them wear no fade', (
    tester,
  ) async {
    await _dock(tester, 2400);
    expect(find.byKey(const ValueKey('works-filters')), findsOneWidget);
    expect(_fades(tester), 0);
  });

  testWidgets('scrolled to its end, only the start fades', (tester) async {
    await _dock(tester, 320);
    await tester.drag(find.byType(WorkFilterDock), const Offset(-5000, 0));
    await tester.pumpAndSettle();
    final mask = tester.widget<EdgeMask>(find.byType(EdgeMask));
    expect(mask.before, isTrue);
    expect(mask.after, isFalse);
  });

  testWidgets('a right-to-left row fades on the left, where its more is', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: EdgeFadeRow(
              children: [for (var i = 0; i < 30; i++) _pill(i)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mask = tester.widget<EdgeMask>(find.byType(EdgeMask));
    expect(mask.before, isTrue, reason: 'the left edge');
    expect(mask.after, isFalse, reason: 'the right edge is its start');
  });

  testWidgets('a sideways list built lazily fades as a row does', (
    tester,
  ) async {
    Widget list(int n) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 48,
          child: EdgeFade(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [for (var i = 0; i < n; i++) _pill(i)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(list(2));
    await tester.pumpAndSettle();
    expect(_fades(tester), 0);
    await tester.pumpWidget(list(40));
    await tester.pumpAndSettle();
    expect(_fades(tester), 1);
  });

  test('a sideways fade is as wide as the server\'s: 26 pixels', () {
    expect(edgeFadeX, 26);
    expect(const EdgeFadeRow(children: []).fade, 26);
  });
}
