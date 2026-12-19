import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/work_form_screen.dart';

import '../support/memory_library.dart';

void main() {
  const long =
      'The Strange Case of the Very Long Title That Goes On Past Any Phone';

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkFormScreen(store: MemoryLibrary(), initialTitle: long),
      ),
    );
    await tester.pumpAndSettle();
  }

  double heightOf(WidgetTester tester, String label) =>
      tester.getSize(find.widgetWithText(TextField, label)).height;

  testWidgets('a long title in the work form wraps, rather than running off '
      'the edge of its field', (tester) async {
    await open(tester);
    expect(find.text(long), findsOneWidget);
    expect(heightOf(tester, 'Title'), greaterThan(heightOf(tester, 'Year')));
  });

  testWidgets('a long name typed as the author wraps in its field too', (
    tester,
  ) async {
    await open(tester);
    final author = find.widgetWithText(TextField, 'Author');
    final before = tester.getSize(author).height;
    await tester.enterText(author, long);
    await tester.pump();
    expect(tester.getSize(author).height, greaterThan(before));
  });
}
