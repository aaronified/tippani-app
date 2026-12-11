import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/works_view.dart';
import 'package:tippani/widgets/alphabet_rail.dart';

// A reader with a long library presses a letter on the strip beside the list and the list goes to the titles that
// start with it. This knows the screen: what is drawn, what is pressed, what is then in view.

int _n = 0;

Work _w(String title) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: '',
  year: 2000,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  final latin = [
    for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
      for (var i = 1; i <= 3; i++) _w('$c title $i'),
  ];
  final others = [_w('বাংলা বই'), _w('Ελλάδα'), _w('1984'), _w('Éclair')];

  Future<void> open(WidgetTester tester, List<Work> works) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorksView(
            works: works,
            onOpen: (_) {},
            sectionKey: 'books',
            prefs: prefs,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('pressing a letter takes the list to the titles under it', (
    tester,
  ) async {
    await open(tester, [...latin, ...others]);
    expect(find.text('T title 1'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rail-T')));
    await tester.pumpAndSettle();
    expect(find.textContaining('T title'), findsWidgets);
    expect(find.text('A title 1'), findsNothing);
  });

  testWidgets('dragging down the strip follows the thumb through the letters', (
    tester,
  ) async {
    await open(tester, [...latin, ...others]);
    final rail = tester.getRect(find.byKey(const ValueKey('alphabet-rail')));
    final g = await tester.startGesture(rail.topCenter + const Offset(0, 4));
    await g.moveTo(rail.center);
    await tester.pump();
    expect(find.byKey(const ValueKey('rail-bubble')), findsOneWidget);
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rail-bubble')), findsNothing);
    expect(find.text('A title 1'), findsNothing);
  });

  testWidgets('names in other scripts and digits share one stop, #', (
    tester,
  ) async {
    await open(tester, [...latin, ...others]);
    expect(find.byKey(const ValueKey('rail-#')), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-A')), findsOneWidget);
    // no stop for any other alphabet
    expect(find.text('Ε'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rail-Z')));
    await tester.pumpAndSettle();
    expect(find.text('1984'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rail-#')));
    await tester.pumpAndSettle();
    expect(find.text('1984'), findsOneWidget);
  });

  testWidgets('a short list has no strip', (tester) async {
    await open(tester, latin.take(5).toList());
    expect(find.byKey(const ValueKey('alphabet-rail')), findsNothing);
  });

  testWidgets('a list in order of year has no strip', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester, [...latin, ...others]);
    await tester.tap(find.byKey(const ValueKey('works-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Year, newest first').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alphabet-rail')), findsNothing);
  });

  test('which stop a name files under', () {
    expect(railLetter('The Odyssey'), 'T');
    expect(railLetter('Éclair'), 'E');
    expect(railLetter('"Quoted"'), 'Q');
    expect(railLetter('Ελλάδα'), '#');
    expect(railLetter('বাংলা'), '#');
    expect(railLetter('1984'), '#');
    expect(railLetter('Ørsted'), 'O');
    expect(railLetter(''), '#');
  });
}
