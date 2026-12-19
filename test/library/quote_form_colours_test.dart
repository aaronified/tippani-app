import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/account/prefs_effects.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/memory_library.dart';

void main() {
  testWidgets('the chosen colour keeps its swatch and wears a check on it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: QuoteFormScreen(store: MemoryLibrary())),
    );
    await tester.pumpAndSettle();
    final blue = find.byKey(const ValueKey('colour-blue'));
    await tester.ensureVisible(blue);
    await tester.tap(blue);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: blue, matching: find.byIcon(Ti.check)),
      findsOneWidget,
    );
    expect(tester.widget<ChoiceChip>(blue).showCheckmark, isFalse);
  });

  testWidgets('a long category name wraps in its chip instead of losing its '
      'last letters', (tester) async {
    const name = 'A category name long enough to wrap';
    PrefsEffects.apply(ServerPrefs({'catName2': name}));
    addTearDown(() => PrefsEffects.apply(ServerPrefs.empty));
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: QuoteFormScreen(store: MemoryLibrary())),
    );
    await tester.pumpAndSettle();
    final p = tester.renderObject<RenderParagraph>(find.text(name));
    expect(p.didExceedMaxLines, isFalse);
    final oneLine = tester.getSize(find.text('green')).height;
    expect(p.size.height, greaterThan(oneLine));
  });
}
