import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';

import '../support/work_page_rig.dart';

/// What a reader does to a work's details on its page: press a field's pencil, type over it, press its tick. The
/// server replaces the whole record on a save, so what a field does not show has to survive it.
void main() {
  const book = {
    'author': 'Henry David Thoreau',
    'translator': 'A. Translator',
    'description': 'Old words.',
    'genres': ['Essay'],
    'series': '',
    'series_index': 0,
    'publisher': 'Ticknor',
    'pages': 352,
    'isbn': '9780142437681',
    'links': 'https://example.org/walden',
    'cover_path': 'abc.png',
  };

  /// Presses [field]'s pencil, types [text] into the field that opens in place, and presses its tick.
  Future<void> change(WidgetTester tester, String field, String text) async {
    await tester.tap(find.byTooltip('Edit $field'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> tick(WidgetTester tester, String field) async {
    await tester.tap(find.byTooltip('Save $field'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a book\'s details are changed in place, saved on the server, and shown',
    (tester) async {
      final rig = await WorkPageRig.open(tester, record: book);
      expect(find.text('Old words.'), findsOneWidget);
      expect(find.text('https://example.org/walden'), findsOneWidget);
      await WorkPageRig.showEmptyFields(tester);
      await change(tester, 'Description', 'New words.');
      await tick(tester, 'Description');
      await change(tester, 'Series', 'Walden cycle');
      await tick(tester, 'Series');
      await change(tester, 'Pages', '360');
      await tick(tester, 'Pages');
      final sent = rig.server.updated.last;
      expect(sent.path, '/books/3');
      expect(sent.body['description'], 'New words.');
      expect(sent.body['series'], 'Walden cycle');
      expect(sent.body['pages'], 360);
      // what the page never showed is sent back as it was
      expect(sent.body['translator'], 'A. Translator');
      expect(sent.body['cover_path'], 'abc.png');
      expect(sent.body['isbn'], '9780142437681');
      expect(sent.body['genres'], ['Essay']);
      expect(find.text('New words.'), findsOneWidget);
      expect(find.text('Walden cycle'), findsOneWidget);
    },
  );

  testWidgets('a saved detail shows at once, before the server has answered', (
    tester,
  ) async {
    final rig = await WorkPageRig.open(tester, record: book);
    final release = Completer<void>();
    rig.server.writesWait = release.future;
    await change(tester, 'Publisher', 'Penguin');
    await tester.tap(find.byTooltip('Save Publisher'));
    // the server has not answered the write; the phone's own copy is what the page shows
    await tester.pump();
    await tester.pump();
    expect(find.text('Penguin'), findsOneWidget);
    expect(find.text('Ticknor'), findsNothing);
    release.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a film is not asked for pages or an ISBN', (tester) async {
    final rig = await WorkPageRig.open(
      tester,
      kind: WorkKind.film,
      record: {'director': 'Someone', 'description': 'A film.'},
    );
    expect(find.byTooltip('Edit Pages'), findsNothing);
    expect(find.byTooltip('Edit ISBN'), findsNothing);
    await change(tester, 'Description', 'A better film.');
    await tick(tester, 'Description');
    final sent = rig.server.updated.last;
    expect(sent.path, '/movies/3');
    expect(sent.body['description'], 'A better film.');
    expect(sent.body.containsKey('pages'), isFalse);
    expect(sent.body['director'], 'Someone');
  });

  testWidgets(
    'pages that are not a number are refused before anything is sent',
    (tester) async {
      final rig = await WorkPageRig.open(tester, record: book);
      await change(tester, 'Pages', 'lots');
      await tick(tester, 'Pages');
      expect(find.textContaining('must be numbers'), findsOneWidget);
      expect(rig.server.updated, isEmpty);
    },
  );

  testWidgets(
    'a refusal is shown in the server\'s words and the page goes back to what the server holds',
    (tester) async {
      final rig = await WorkPageRig.open(tester, record: book);
      rig.server.failUpdatesWith = 409;
      await change(tester, 'Description', 'New words.');
      await tick(tester, 'Description');
      expect(find.textContaining('refused'), findsOneWidget);
      expect(find.text('Old words.'), findsOneWidget);
      expect(find.text('New words.'), findsNothing);
    },
  );

  testWidgets(
    'a work that is not on the server keeps its server fields locked',
    (tester) async {
      await WorkPageRig.open(tester, synced: false);
      expect(find.byTooltip('Edit Series'), findsNothing);
      expect(
        find.textContaining('Anything without a pencil is kept on your server'),
        findsOneWidget,
      );
      // what the phone holds is still its to change
      expect(find.byTooltip('Edit Title'), findsOneWidget);
    },
  );

  testWidgets('a phone that is no longer paired is not offered the edits', (
    tester,
  ) async {
    await WorkPageRig.open(tester, paired: false);
    expect(find.text('Find it online'), findsNothing);
  });
}
