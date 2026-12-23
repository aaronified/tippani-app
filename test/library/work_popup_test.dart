import 'package:flutter/material.dart';
import 'package:tippani/library/models.dart';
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
    for (final label in ['Share', 'Delete this work']) {
      expect(await WorkPageRig.offers(tester, label), isTrue, reason: label);
    }
  });

  testWidgets(
    'the top bar is the title and the cover, said once, and it squeezes when the page is scrolled',
    (tester) async {
      await WorkPageRig.open(
        tester,
        record: book,
        cover: '0123456789abcdef.jpg',
        creator: 'Henry Thoreau',
      );
      // the title is not repeated in the page under the bar
      final named = find
          .text('Walden')
          .evaluate()
          .where(
            (e) => find
                .ancestor(
                  of: find.byElementPredicate((x) => x == e),
                  matching: find.byKey(const ValueKey('work-cover')),
                )
                .evaluate()
                .isEmpty,
          );
      expect(named, hasLength(2), reason: 'the bar, and the Title row');
      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();
      final bar = tester.getTopLeft(find.byKey(const ValueKey('work-cover')));
      final before = tester.getSize(find.byKey(const ValueKey('work-cover')));
      expect(bar.dy, lessThan(200), reason: 'the cover stands in the top bar');
      await tester.drag(WorkPageRig.pageScroll, const Offset(0, -400));
      await tester.pumpAndSettle();
      final after = tester.getSize(find.byKey(const ValueKey('work-cover')));
      expect(after.height, lessThan(before.height - 20));
      expect(find.text('Walden'), findsWidgets, reason: 'named in the bar');
      // the squeezed bar's subtext is the author (and the year), drawn in the bar and not in the page under it
      final said = find.textContaining('Henry Thoreau');
      expect(said, findsWidgets);
      expect(
        tester.getTopLeft(said.first).dy,
        inExclusiveRange(0, 120),
        reason: 'in the bar',
      );
    },
  );

  testWidgets(
    'a work with no cover wears its letter on its page, as its shelf draws it',
    (tester) async {
      await WorkPageRig.open(tester, record: book);
      final cover = find.byKey(const ValueKey('work-cover'));
      expect(
        find.descendant(of: cover, matching: find.text('W')),
        findsOneWidget,
        reason: 'the monogram the shelf shows for Walden',
      );
      expect(
        find.descendant(of: cover, matching: find.text('Walden')),
        findsNothing,
        reason: 'not a second design carrying the title',
      );
    },
  );

  testWidgets('pressing the cover opens it full screen, with Change on it', (
    tester,
  ) async {
    await WorkPageRig.open(tester, record: book, cover: '0123456789abcdef.jpg');
    await tester.tap(find.byKey(const ValueKey('work-cover')));
    await tester.pumpAndSettle();
    expect(find.text('Change'), findsOneWidget);
    expect(find.byTooltip('Close'), findsWidgets);
  });

  testWidgets('Details lists the title first, with genres joined in one row', (
    tester,
  ) async {
    // the author is named under the title, so Details does not list it again
    await WorkPageRig.open(tester, record: book, creator: 'J. K. Rowling');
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

  testWidgets('ids the record is pinned to become link chips', (tester) async {
    await WorkPageRig.open(
      tester,
      kind: WorkKind.film,
      record: {...book, 'tmdb_id': 603, 'imdb_id': 'tt0133093'},
    );
    expect(find.widgetWithText(ActionChip, 'TMDB'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'IMDb'), findsOneWidget);
  });

  testWidgets('the creator has a pencil and can be changed', (tester) async {
    final rig = await WorkPageRig.open(tester, record: book);
    await tester.tap(find.byTooltip('Edit Author'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'H. D. Thoreau');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save Author'));
    await tester.pumpAndSettle();
    expect((await rig.library.work(rig.workId))!.creator, 'H. D. Thoreau');
  });

  testWidgets('the year is typed in a box that takes any era', (tester) async {
    final rig = await WorkPageRig.open(tester, record: book);
    await WorkPageRig.showEmptyFields(tester);
    await tester.tap(find.byTooltip('Edit Year'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('year-digits')), '2024');
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save Year'));
    await tester.pumpAndSettle();
    expect((await rig.library.work(rig.workId))!.year, 2024);
  });
}
