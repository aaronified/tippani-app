import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

/// SERIES AND SERIES # ARE TWO FIELDS ON A WORK'S PAGE, as they are on the server: the name has no number in it, and a
/// number has its own pencil. Changing one leaves the other as it was.
void main() {
  const record = {'series': 'Mythos', 'series_index': 3};

  Future<void> change(WidgetTester t, String field, String text) async {
    await t.tap(find.byTooltip('Edit $field'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), text);
    await t.pump();
    await t.tap(find.byTooltip('Save $field'));
    await t.pumpAndSettle();
  }

  testWidgets('the name and the number each have a field and change alone', (
    t,
  ) async {
    final rig = await WorkPageRig.open(t, record: record);
    expect(find.text('Mythos'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await change(t, 'Series #', '5');
    var sent = rig.server.updated.last.body;
    expect(sent['series'], 'Mythos');
    expect(sent['series_index'], 5);
    await change(t, 'Series', 'Cosmos');
    sent = rig.server.updated.last.body;
    expect(sent['series'], 'Cosmos');
    expect(sent['series_index'], 5);
    expect(find.text('Cosmos'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });
}
