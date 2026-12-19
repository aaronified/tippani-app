import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

void main() {
  final long = List.filled(
    120,
    'Simplicity, simplicity, simplicity.',
  ).join(' ');

  double descriptionHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(const ValueKey('work-description'))).height;

  testWidgets('a long description reads a few lines with Show more, and '
      'opens whole when pressed', (tester) async {
    await WorkPageRig.open(tester, record: {'description': long});
    expect(find.text('Show more'), findsOneWidget);
    final folded = descriptionHeight(tester);
    expect(folded, lessThan(400));
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(descriptionHeight(tester), greaterThan(folded * 2));
  });

  testWidgets('a short description has no Show more', (tester) async {
    await WorkPageRig.open(tester, record: {'description': 'A pond.'});
    expect(find.text('A pond.'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });
}
