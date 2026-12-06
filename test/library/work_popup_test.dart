import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

/// The work popup as the approved mockup draws it: a header with only the close cross, what the menu used to hold
/// now on the page, and the title edited in the first row of Details.
void main() {
  const book = {
    'author': 'J. K. Rowling',
    'description': 'A boy and a letter.',
    'genres': ['Fantasy', 'Young adult'],
    'publisher': 'Bloomsbury',
    'pages': 223,
    'isbn': '9780747532699',
    'links': 'https://openlibrary.org/works/OL1W | Open Library',
  };

  testWidgets('the header has no menu and the page carries the actions', (
    tester,
  ) async {
    await WorkPageRig.open(tester, record: book);
    expect(find.byTooltip('Show menu'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    for (final label in ['Choose a cover', 'Share', 'Delete this work']) {
      expect(await WorkPageRig.offers(tester, label), isTrue, reason: label);
    }
  });

  testWidgets('Details lists the title first, with genres joined in one row', (
    tester,
  ) async {
    await WorkPageRig.open(tester, record: book);
    expect(find.text('DETAILS'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Title')).dy,
      lessThan(tester.getTopLeft(find.text('Publisher')).dy),
    );
    expect(find.text('Fantasy, Young adult'), findsOneWidget);
    expect(find.text('Author'), findsNothing);
    expect(find.text('Media type'), findsNothing);
  });

  testWidgets('the title is renamed from its row in Details', (tester) async {
    final rig = await WorkPageRig.open(tester, record: book);
    await tester.tap(find.byTooltip('Edit Title'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Walden; or, Life');
    await tester.tap(find.byTooltip('Save Title'));
    await tester.pumpAndSettle();
    expect((await rig.library.work(rig.workId))!.title, 'Walden; or, Life');
  });

  testWidgets('a link is a chip in its own section', (tester) async {
    await WorkPageRig.open(tester, record: book);
    expect(find.text('LINKS'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Open Library'), findsOneWidget);
  });
}
