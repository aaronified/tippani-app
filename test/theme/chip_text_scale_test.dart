import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/memory_library.dart';

/// CHIPS LAY OUT AT LARGE TEXT (issue #355). Material asserts, in debug builds, that nothing in a chip is taller than
/// the chip's row; the app's taller glyph slot broke that for every chip without an avatar above about 160% text, chosen
/// or not. A layout failure fails the test by itself. Knows the app's theme by name, as chip_look_test does: the matrix
/// of chip kinds is more than any one screen draws. The second test is the screen where it was found (A-249).
void main() {
  const label = Text('Paused');
  const avatar = Icon(Ti.layoutBoard, size: 16);
  final chips = <String, Widget Function(bool chosen)>{
    'choice': (on) =>
        ChoiceChip(label: label, selected: on, onSelected: (_) {}),
    'choice with an avatar': (on) => ChoiceChip(
      avatar: avatar,
      label: label,
      selected: on,
      onSelected: (_) {},
    ),
    'filter': (on) =>
        FilterChip(label: label, selected: on, onSelected: (_) {}),
    'filter with an avatar': (on) => FilterChip(
      avatar: avatar,
      label: label,
      selected: on,
      onSelected: (_) {},
    ),
    'input': (on) => InputChip(label: label, selected: on, onDeleted: () {}),
    'action': (_) => ActionChip(label: label, onPressed: () {}),
    'action with an avatar': (_) =>
        ActionChip(avatar: avatar, label: label, onPressed: () {}),
    'a colour swatch': (on) => ChoiceChip(
      avatar: const CircleAvatar(backgroundColor: Colors.amber),
      showCheckmark: false,
      label: label,
      selected: on,
      onSelected: (_) {},
    ),
    'plain': (_) => const Chip(label: label),
    'compact': (_) =>
        const Chip(label: label, visualDensity: VisualDensity.compact),
  };

  for (final scale in [1.0, 1.75, 2.0, 3.0, 4.0]) {
    testWidgets('every kind of chip lays out at ${scale}x text', (t) async {
      final scaler = TextScaler.linear(scale);
      final theme = forTextScale(
        buildTheme(ColorScheme.fromSeed(seedColor: const Color(0xFFB4482D))),
        scaler,
      );
      for (final MapEntry(key: name, value: chip) in chips.entries) {
        for (final chosen in [false, true]) {
          await t.pumpWidget(const SizedBox());
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: MediaQueryData(textScaler: scaler),
                child: Material(child: Center(child: chip(chosen))),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$name, chosen: $chosen');
        }
      }
    });
  }

  testWidgets('the Quotes board and its Favourites chip at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final lib = MemoryLibrary();
    await lib.addQuote(const QuoteDraft(text: 'A stitch in time.'));
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await tester.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(store, controller: c, library: lib),
      ),
    );
    await tester.pumpAndSettle();
    // the app opens on the Library board; Quotes is two along
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('board-next')));
      await tester.pumpAndSettle();
    }
    final favourites = find.widgetWithText(FilterChip, 'Favourites');
    expect(favourites, findsOneWidget);
    await tester.tap(favourites);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(favourites).selected, isTrue);
  });
}
