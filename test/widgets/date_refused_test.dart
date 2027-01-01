// What a date box is called, and what it says when it leaves out part of what was typed (finding A-14). A reader types
// or pastes "May 1897" into a date box: the letters are still refused, as the owner asked ("only allow numbers and
// the different date dividers"), and the box now says so under itself, where the letters went with nothing said and
// 1897 stood as if it were what was typed. The words go once the reader types something the box takes whole. A box
// with no name of its own is "Date" where a month or a day can be given and "Year" where only a year can.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/widgets/date_field.dart';

const _figures = 'Only figures and the dividers / - . can be typed here.';
const _figuresYear = 'Only figures can be typed here.';

void main() {
  Future<DateController> box(
    WidgetTester t, {
    DateSpec spec = DateSpec.workDate,
    String? label,
  }) async {
    final c = DateController(spec);
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: DateBox(controller: c, label: label),
          ),
        ),
      ),
    );
    return c;
  }

  String shown(WidgetTester t) =>
      t.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('letters pasted with a date are left out, and the box says so', (
    t,
  ) async {
    await box(t);
    expect(find.text(_figures), findsNothing);
    await t.enterText(find.byType(TextField), 'May 1897');
    await t.pump();
    expect(shown(t), '1897');
    expect(find.text(_figures), findsOneWidget);
  });

  testWidgets('a word typed into an empty box leaves it empty and says why', (
    t,
  ) async {
    await box(t);
    await t.enterText(find.byType(TextField), 'sometime');
    await t.pump();
    expect(shown(t), isEmpty);
    expect(find.text(_figures), findsOneWidget);
  });

  testWidgets('the words go when the reader types something the box takes', (
    t,
  ) async {
    final c = await box(t);
    await t.enterText(find.byType(TextField), '10 November 1938');
    await t.pump();
    expect(find.text(_figures), findsOneWidget);
    await t.enterText(find.byType(TextField), '10/11/1938');
    await t.pump();
    expect(find.text(_figures), findsNothing);
    expect(find.text('10 November 1938'), findsOneWidget);
    expect(c.fault, isNull);
  });

  testWidgets('a pasted date with its month as a word is not taken as another '
      'date', (t) async {
    final c = await box(t);
    for (final typed in [
      '10 November 1938',
      '5 May 18',
      '10. November 1938',
      'Nov 10, 1938',
    ]) {
      await t.enterText(find.byType(TextField), typed);
      await t.pump();
      expect(shown(t), isEmpty, reason: typed);
      expect(find.text(_figures), findsOneWidget, reason: typed);
      expect(c.changed, isFalse, reason: typed);
    }
    // what the box already held stays as it was
    await t.enterText(find.byType(TextField), '26/05/1897');
    await t.pump();
    await t.enterText(find.byType(TextField), '10 November 1938');
    await t.pump();
    expect(shown(t), '26/05/1897');
  });

  testWidgets('a month typed as a word, key by key, is not run into another '
      'date', (t) async {
    final c = await box(t);
    await t.showKeyboard(find.byType(TextField));
    for (final key in '10 November  1938'.split('')) {
      t.testTextInput.enterText(shown(t) + key);
      await t.pump();
    }
    // as 10/1938 this was October 1938, and a save kept it
    expect(shown(t), '101938');
    expect(c.check(), isFalse);
  });

  testWidgets('figures, dividers and spaces alone are not refused', (t) async {
    await box(t);
    for (final typed in ['7 11 1897', '1897 ', '7-11-1897', '7.11.1897']) {
      await t.enterText(find.byType(TextField), typed);
      await t.pump();
      expect(find.text(_figures), findsNothing, reason: typed);
    }
    // a Bengali keyboard's figures are figures
    await t.enterText(find.byType(TextField), '১৮৯৭');
    await t.pump();
    expect(shown(t), '1897');
    expect(find.text(_figures), findsNothing);
  });

  testWidgets('a date picked on the wheels takes the words away', (t) async {
    await box(t);
    await t.enterText(find.byType(TextField), 'about1897');
    await t.pump();
    expect(find.text(_figures), findsOneWidget);
    await t.tap(find.byTooltip('Pick Date'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Use 1897'));
    await t.pumpAndSettle();
    expect(find.text(_figures), findsNothing);
    expect(shown(t), '1897');
  });

  testWidgets('a box that takes only a year says only figures', (t) async {
    await box(t, spec: DateSpec.searchYear);
    await t.enterText(find.byType(TextField), 'c1897');
    await t.pump();
    expect(shown(t), '1897');
    expect(find.text(_figuresYear), findsOneWidget);
    expect(find.text(_figures), findsNothing);
  });

  testWidgets('a box with no name of its own is Date where a day can be given, '
      'and Year where only a year can', (t) async {
    await box(t);
    expect(find.widgetWithText(TextField, 'Date'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Year'), findsNothing);
    await box(t, spec: DateSpec.searchYear);
    expect(find.widgetWithText(TextField, 'Year'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Date'), findsNothing);
    await box(t, spec: DateSpec.workYear);
    expect(find.widgetWithText(TextField, 'Year'), findsOneWidget);
  });

  testWidgets('a box with a name of its own keeps it', (t) async {
    await box(t, spec: DateSpec.lived, label: 'Born');
    expect(find.widgetWithText(TextField, 'Born'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Date'), findsNothing);
    expect(find.byTooltip('Pick Born'), findsOneWidget);
  });
}
