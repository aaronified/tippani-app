// An edge that fades says "there is more this way"; one that does not, does not. A fade is a layer the size of what it
// fades, drawn on every frame, and a quote card's row of tags or a short sheet has nothing past its edge, so it must
// cost nothing there.
//
// This file knows Flutter's own `ShaderMaskLayer`, the layer a fade is drawn with, because whether one is made is the
// thing measured and a picture of an unfaded row looks the same either way.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/detail/detail_frame.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

int _fades(WidgetTester tester) =>
    tester.layers.whereType<ShaderMaskLayer>().length;

Widget _tag(int i) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8),
  color: Colors.teal,
  child: Text('#tag$i'),
);

void main() {
  testWidgets('a row of tags that fits draws no fade', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EdgeFadeRow(children: [_tag(1), _tag(2)])),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('#tag2'), findsOneWidget);
    expect(_fades(tester), 0);
  });

  testWidgets(
    'a row longer than its room fades, and goes on fading as it is scrolled to its end',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EdgeFadeRow(children: [for (var i = 0; i < 40; i++) _tag(i)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_fades(tester), 1);
      await tester.drag(find.text('#tag3'), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(_fades(tester), 1, reason: 'more both ways');
      await tester.drag(find.byType(EdgeFadeRow), const Offset(-100000, 0));
      await tester.pumpAndSettle();
      expect(find.text('#tag39'), findsOneWidget);
      expect(_fades(tester), 1, reason: 'more behind');
    },
  );

  Widget sheet(int rows) => MaterialApp(
    home: Scaffold(
      body: DetailFrame(
        title: 'Walden',
        children: [
          for (var i = 0; i < rows; i++) ListTile(title: Text('Row $i')),
        ],
      ),
    ),
  );

  testWidgets('a popup whose page fits draws no fade', (tester) async {
    await tester.pumpWidget(sheet(3));
    await tester.pumpAndSettle();
    expect(find.text('Row 2'), findsOneWidget);
    expect(_fades(tester), 0);
  });

  testWidgets(
    'a popup with more below fades, and goes on fading as it is scrolled to its end',
    (tester) async {
      await tester.pumpWidget(sheet(60));
      await tester.pumpAndSettle();
      expect(_fades(tester), 1);
      await tester.drag(find.text('Row 3'), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(_fades(tester), 1);
      await tester.drag(find.text('Row 10'), const Offset(0, -100000));
      await tester.pumpAndSettle();
      expect(find.text('Row 59'), findsOneWidget);
      expect(_fades(tester), 1, reason: 'more above');
    },
  );
}
