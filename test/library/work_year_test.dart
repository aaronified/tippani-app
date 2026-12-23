import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

/// A WORK'S YEAR CAN BE BEFORE 1000 AND BEFORE THE COMMON ERA. The reader presses the pencil on Year, types digits, picks
/// BCE, saves, and the page says "400 BCE"; the phone keeps it as -400, which is how the server holds it.
void main() {
  testWidgets('a year of 400 BCE can be set and is shown as such', (t) async {
    final rig = await WorkPageRig.open(t);
    await WorkPageRig.showEmptyFields(t);
    final year = find.byTooltip('Edit Year');
    await t.scrollUntilVisible(
      year,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(year);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('year-digits')), '400');
    await t.tap(find.byKey(const ValueKey('year-bce')));
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    // the edit row's own tick confirms the draft
    await t.tap(find.byTooltip('Save Year'));
    await t.pumpAndSettle();
    expect(find.text('400 BCE'), findsOneWidget);
    expect(
      find.textContaining('· 400 BCE'),
      findsWidgets,
      reason: 'the page header says it the same way, not as -400',
    );
    expect((await rig.library.works()).single.year, -400);
  });

  testWidgets('a year of 0 is refused with a sentence', (t) async {
    await WorkPageRig.open(t);
    await WorkPageRig.showEmptyFields(t);
    final year = find.byTooltip('Edit Year');
    await t.scrollUntilVisible(
      year,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(year);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('year-digits')), '0');
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    expect(find.textContaining('A year from 1 to 3000 CE'), findsOneWidget);
  });

  /// Presses Year's pencil, types [digits], picks the era, optionally flips Circa, and confirms both ticks.
  Future<void> setYear(
    WidgetTester t,
    String digits, {
    bool bce = false,
    bool circa = false,
    bool clear = false,
  }) async {
    final year = find.byTooltip('Edit Year');
    await t.scrollUntilVisible(
      year,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(year);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('year-digits')), digits);
    if (bce) await t.tap(find.byKey(const ValueKey('year-bce')));
    if (circa) await t.tap(find.byKey(const ValueKey('year-circa')));
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Save Year'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'a circa year reads "c. 300 BCE" and turning Circa off drops it',
    (t) async {
      final rig = await WorkPageRig.open(t);
      await WorkPageRig.showEmptyFields(t);
      await setYear(t, '300', bce: true, circa: true);
      expect(find.text('c. 300 BCE'), findsOneWidget);
      expect(find.textContaining('· c. 300 BCE'), findsWidgets);
      final w = (await rig.library.works()).single;
      expect((w.year, w.yearCirca), (-300, true));

      // the flag alone is an edit: same year, Circa off
      final year = find.byTooltip('Edit Year');
      await t.tap(year);
      await t.pumpAndSettle();
      expect(
        t.widget<FilterChip>(find.byKey(const ValueKey('year-circa'))).selected,
        isTrue,
        reason: 'the dialog opens as the year was saved',
      );
      await t.tap(find.byKey(const ValueKey('year-circa')));
      await t.pump();
      await t.tap(find.byTooltip('Save'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Save Year'));
      await t.pumpAndSettle();
      expect(find.text('300 BCE'), findsOneWidget);
      expect(find.textContaining('c. 300'), findsNothing);
      expect((await rig.library.works()).single.yearCirca, isFalse);
    },
  );

  testWidgets('a circa CE year reads "c. 1558"', (t) async {
    await WorkPageRig.open(t);
    await WorkPageRig.showEmptyFields(t);
    await setYear(t, '1558', circa: true);
    expect(find.text('c. 1558'), findsOneWidget);
  });
}
