// A date typed with spaces (finding A-14). A reader types "7 11 1897" into a date box: the spaces are taken as the
// dividers they were meant as and the box holds 7/11/1897, where it dropped them and held 7111897. A space with no
// figure before it is still nothing.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/widgets/date_field.dart';

void main() {
  Future<DateController> box(WidgetTester t) async {
    final c = DateController(DateSpec.workDate);
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: DateBox(controller: c, label: 'Year'),
          ),
        ),
      ),
    );
    return c;
  }

  String shown(WidgetTester t) =>
      t.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('spaces between the figures are the dividers of the date', (
    t,
  ) async {
    final c = await box(t);
    await t.enterText(find.byType(TextField), '7 11 1897');
    await t.pump();
    expect(shown(t), '7/11/1897');
    expect(c.fault, isNull);
    expect(c.value?.year, 1897);
    expect(c.value?.month, 11);
    expect(c.value?.day, 7);
  });

  testWidgets('a space before any figure, or a second one, adds nothing', (
    t,
  ) async {
    await box(t);
    await t.enterText(find.byType(TextField), '  11  1897');
    await t.pump();
    expect(shown(t), '11/1897');
  });

  testWidgets('a year pasted with a space after it is still that year', (
    t,
  ) async {
    final c = await box(t);
    await t.enterText(find.byType(TextField), '1897 ');
    await t.pump();
    expect(shown(t), '1897');
    expect(c.fault, isNull);
    expect(c.value?.year, 1897);
  });
}
