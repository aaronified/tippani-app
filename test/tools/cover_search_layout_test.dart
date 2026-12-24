import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/cover_search_screen.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/cover_search.dart';

import '../support/memory_library.dart';

// How the cover search looks to a reader when there is no cover to show: room between the fields, a button to press,
// and the app's empty state.

class _Nothing implements CoverSearch {
  @override
  bool get available => true;

  @override
  Future<List<CoverOption>> find({
    required WorkKind kind,
    String title = '',
    String creator = '',
    String isbn = '',
    int? year,
  }) async => const [];

  @override
  Future<Uint8List> download(String url) async => Uint8List(0);
}

const author = 'Alexandra Bartholomew-Winterbottom';

Future<void> open(WidgetTester tester, {double textScale = 1}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final work = await MemoryLibrary().addWork(
    const WorkDraft(title: 'Walden', creator: author),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: CoverSearchScreen(search: _Nothing(), work: work),
    ),
  );
  await tester.pumpAndSettle();
}

Rect field(WidgetTester tester, String label) =>
    tester.getRect(find.widgetWithText(TextField, label));

void main() {
  testWidgets('the fields stand clear of the bar and of one another', (
    tester,
  ) async {
    await open(tester);
    final bar = tester.getRect(find.byType(ShellAppBar));
    expect(field(tester, 'Title').top - bar.bottom, greaterThanOrEqualTo(16));
    expect(
      field(tester, 'Author').top - field(tester, 'Title').bottom,
      greaterThanOrEqualTo(8),
    );
    expect(
      field(tester, 'ISBN').top - field(tester, 'Author').bottom,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('Search is a button as wide as the fields', (tester) async {
    await open(tester);
    final search = tester.getRect(
      find.ancestor(
        of: find.text('Search'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(search.width, field(tester, 'Title').width);
    expect(search.top, greaterThan(field(tester, 'ISBN').bottom));
  });

  testWidgets('no cover found is said with a picture, under the search', (
    tester,
  ) async {
    await open(tester);
    final words = tester.getRect(find.text('No cover found'));
    final picture = tester.getRect(find.byIcon(Ti.photoOff));
    expect(picture.bottom, lessThan(words.top));
    expect(
      picture.top,
      greaterThan(tester.getRect(find.text('Search')).bottom),
    );
    expect(
      find.text('Try the ISBN, or another spelling of the title.'),
      findsOneWidget,
    );
  });

  testWidgets('a long author is read whole at large text', (tester) async {
    await open(tester, textScale: 1.5);
    final words = tester.state<ScrollableState>(
      find.descendant(
        of: find.widgetWithText(TextField, 'Author'),
        matching: find.byType(Scrollable),
      ),
    );
    // nothing of the name is scrolled out of the field
    expect(words.position.maxScrollExtent, 0);
  });
}
