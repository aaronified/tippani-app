// The top of a popup whose page prints its own large name (a person's, a character's): what a reader sees there before
// and after that name has scrolled away. The rows are stand-ins for a long page; the name's key is what such a page
// hands the popup.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/detail/detail_frame.dart';
import 'package:tippani/screens/person_parts.dart';
import 'package:tippani/screens/person_screen.dart';

void main() {
  const name = 'Graham Greene';

  Future<void> open(
    WidgetTester tester,
    Widget Function(BuildContext) page, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDetailSheet<void>(context, page),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Widget longPage(GlobalKey big) => DetailFrame(
    title: name,
    subtitle: 'Person',
    bigTitle: big,
    children: [
      Text(name, key: big, style: const TextStyle(fontSize: 28)),
      for (var i = 0; i < 40; i++) SizedBox(height: 48, child: Text('Row $i')),
    ],
  );

  double sheetTop(WidgetTester tester) =>
      tester.getTopLeft(find.byType(BottomSheet)).dy;

  Rect close(WidgetTester tester) => tester.getRect(find.byTooltip('Close'));

  Rect grip(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('sheet-grip')));

  testWidgets('a person\'s page starts right under the grip and the close '
      'button', (tester) async {
    await open(
      tester,
      (_) => PersonScreen(id: 0, name: name, onFilter: (_) {}),
    );
    expect(grip(tester).center.dy - sheetTop(tester), 24);
    expect(grip(tester).center.dx, 206);
    expect(close(tester).center.dy - sheetTop(tester), 24);
    // the portrait and the large name are the first thing on the page
    final hero = tester.getRect(find.byType(PersonHero));
    expect(hero.top - sheetTop(tester), greaterThanOrEqualTo(48));
    expect(hero.top - sheetTop(tester), lessThan(80));
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'at text ${scale}x the name that fills the header moves neither '
      'the page nor the close button',
      (tester) async {
        final big = GlobalKey();
        await open(tester, (_) => longPage(big), textScale: scale);
        final button = close(tester);
        expect(button.center.dy - sheetTop(tester), 24, reason: 'by the grip');
        final row = tester.getRect(find.text('Row 5'));

        final list = tester.widget<ListView>(find.byType(ListView)).controller!;
        list.jumpTo(300);
        await tester.pumpAndSettle();

        expect(tester.getRect(find.text('Row 5')), row.translate(0, -300));
        expect(close(tester), button);
        final said = tester.getRect(find.text('Person'));
        final named = tester.getRect(find.text(name).hitTestable());
        expect(named.bottom, lessThanOrEqualTo(said.top));
        expect(named.top, greaterThanOrEqualTo(grip(tester).bottom));
        expect(named.right, lessThanOrEqualTo(button.left));
        expect(said.right, lessThanOrEqualTo(button.left));
      },
    );
  }

  testWidgets(
    'the close button is the same size as on a popup with a heading',
    (tester) async {
      await open(
        tester,
        (_) => const DetailFrame(title: 'Quote', children: []),
        textScale: 2,
      );
      final headed = close(tester).size;
      Navigator.of(tester.element(find.byType(DetailFrame))).pop();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      final big = GlobalKey();
      await open(tester, (_) => longPage(big), textScale: 2);
      expect(close(tester).center.dy - sheetTop(tester), 24);
      expect(close(tester).size, headed);
    },
  );
}
