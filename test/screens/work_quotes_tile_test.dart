import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/memory_library.dart';
import '../support/work_page_rig.dart' show NoPicker;

/// The small tiles beside a work's shelf say what forms of it the reader has. Its quotes are one, once there is one:
/// a quote mark with an "on this phone" tick and no number said nothing about nothing (review F-055).
void main() {
  Future<void> open(WidgetTester tester, {required int quotes}) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    for (var i = 0; i < quotes; i++) {
      await lib.addQuote(QuoteDraft(text: 'Line $i.', workId: w.id));
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(const ColorScheme.light()),
        home: WorkScreen(store: lib, workId: w.id, picker: NoPicker()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a work with no quotes has no quotes tile, only the way to add '
      'one', (tester) async {
    await open(tester, quotes: 0);
    expect(find.byTooltip('No quotes yet · Offline'), findsNothing);
    expect(find.text('Add a quote'), findsOneWidget);
    expect(find.text('No quotes saved'), findsOneWidget);
  });

  testWidgets('at 150% text the tile\'s corner badge holds its tick, and a '
      'tap says what it means', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, quotes: 2);
    final tile = find.byTooltip('Quotes 2 · Offline');
    final tick = find.descendant(of: tile, matching: find.byIcon(Ti.check));
    final badge = find.ancestor(of: tick, matching: find.byType(Container));
    final ring = tester.getSize(badge.first);
    final glyph = tester.getSize(
      find.descendant(of: tick, matching: find.byType(RichText)),
    );
    expect(ring.width, greaterThanOrEqualTo(glyph.width + 4));
    expect(ring.width, ring.height);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Quotes 2 · Offline'), findsOneWidget);
  });

  testWidgets('a work with quotes counts them on its tile', (tester) async {
    await open(tester, quotes: 2);
    expect(find.byTooltip('Quotes 2 · Offline'), findsOneWidget);
  });
}
