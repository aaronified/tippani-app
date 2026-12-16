import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

/// A WORK'S YEAR CAN BE BEFORE 1000 AND BEFORE THE COMMON ERA. The reader presses the pencil on Year, types digits, picks
/// BCE, saves, and the page says "400 BCE"; the phone keeps it as -400, which is how the server holds it.
void main() {
  testWidgets('a year of 400 BCE can be set and is shown as such', (t) async {
    final rig = await WorkPageRig.open(t);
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
}
