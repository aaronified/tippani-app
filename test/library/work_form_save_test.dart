import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/work_form_screen.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

void main() {
  Future<void> open(WidgetTester tester, Widget form) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: form));
    await tester.pumpAndSettle();
  }

  bool saveIsLive(WidgetTester tester) =>
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .onPressed !=
      null;

  testWidgets('an empty Add a work form cannot be saved until it has a title', (
    tester,
  ) async {
    await open(tester, WorkFormScreen(store: MemoryLibrary()));
    expect(saveIsLive(tester), isFalse);
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Walden');
    await tester.pump();
    expect(saveIsLive(tester), isTrue);
  });

  testWidgets('a work added to a series says which series it goes into', (
    tester,
  ) async {
    await open(
      tester,
      WorkFormScreen(
        store: MemoryLibrary(),
        initialTitle: 'Mort',
        seriesName: 'Discworld',
        seriesNumber: 4,
      ),
    );
    expect(find.text('Goes into Discworld as number 4.'), findsOneWidget);
  });

  testWidgets('with no server to write to, neither Genres nor Description has '
      'a pencil, and the card says why', (tester) async {
    await WorkPageRig.open(tester, synced: false);
    expect(find.byTooltip('Edit Genres'), findsNothing);
    expect(find.byTooltip('Edit Description'), findsNothing);
    expect(
      find.textContaining('Anything without a pencil is kept on your server'),
      findsOneWidget,
    );
  });
}
