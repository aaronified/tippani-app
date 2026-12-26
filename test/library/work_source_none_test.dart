import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';

import '../support/work_page_rig.dart';

// "Find it online" with no match: the reader changes the words and searches again, and picks from what comes back.

const walden = {
  'source': 'google',
  'source_id': 'gb-1',
  'title': 'Walden; or, Life in the Woods',
  'author': 'Henry David Thoreau',
  'published_year': 1854,
  'google_id': 'gb-1',
};

Map<String, Object?> asked(String lookup) =>
    jsonDecode(lookup.substring(lookup.indexOf(' ') + 1))
        as Map<String, Object?>;

Future<void> type(WidgetTester tester, String label, String words) =>
    tester.enterText(find.widgetWithText(TextField, label), words);

Future<void> search(WidgetTester tester) async {
  await tester.tap(find.text('Search'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a book with no match has its words to change and search by again, and they are not saved to it',
    (tester) async {
      final rig = await WorkPageRig.open(tester, record: {'author': 'Toro'});
      await WorkPageRig.menu(tester, 'Find it online');
      expect(find.text('Nothing matched'), findsOneWidget);
      // no question while there is nothing to choose between
      expect(find.text('Which one is it?'), findsNothing);

      rig.server.bookCandidates = [walden];
      await type(tester, 'Title', 'Life in the Woods');
      await type(tester, 'Author', 'Thoreau');
      await search(tester);
      expect(asked(rig.server.lookups.last), {
        ...asked(rig.server.lookups.first),
        'title': 'Life in the Woods',
        'author': 'Thoreau',
      });
      expect(find.text('Which one is it?'), findsOneWidget);
      expect(find.text('Nothing matched'), findsNothing);

      await tester.tap(find.text('Walden; or, Life in the Woods'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link'));
      await tester.pumpAndSettle();
      final sent = rig.server.updated.single;
      expect(sent.body['source_id'], 'gb-1');
      expect(sent.body['title'], 'Walden');
    },
  );

  testWidgets('a film is searched again by title and year', (tester) async {
    final rig = await WorkPageRig.open(tester, kind: WorkKind.film);
    await WorkPageRig.menu(tester, 'Find it online');
    expect(find.widgetWithText(TextField, 'Author'), findsNothing);
    await type(tester, 'Title', 'Walden Pond');
    await type(tester, 'Year', '2011');
    await search(tester);
    expect(rig.server.lookups, hasLength(2));
    expect(asked(rig.server.lookups.last)['title'], 'Walden Pond');
    expect(asked(rig.server.lookups.last)['year'], 2011);
    expect(find.text('Nothing matched'), findsOneWidget);
  });

  testWidgets('after a lookup the server refused, it can be tried again', (
    tester,
  ) async {
    final rig = await WorkPageRig.open(tester);
    rig.server.lookupRefusal = 'No source is configured.';
    await WorkPageRig.menu(tester, 'Find it online');
    expect(
      find.text("Couldn't fetch: No source is configured"),
      findsOneWidget,
    );
    rig.server
      ..lookupRefusal = null
      ..bookCandidates = [walden];
    await search(tester);
    expect(find.text('No source is configured.'), findsNothing);
    expect(find.text('Walden; or, Life in the Woods'), findsOneWidget);
  });
}
