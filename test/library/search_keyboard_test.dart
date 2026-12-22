import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

/// THE SEARCH BOX KEEPS ITS FOCUS WHEN THE KEYBOARD COMES UP. It once did not: the keyboard changed the page's padding, the
/// page was rebuilt as a new screen, and the box lost the cursor (the screen blinked, and nothing was typed). A person's
/// view of it: tap the box, the keyboard rises, the cursor is still in it and what is typed lands there.
void main() {
  testWidgets(
    'tapping the search box and the keyboard rising keeps the cursor',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store);
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(store, controller: c, library: MemoryLibrary()),
        ),
      );
      await t.pumpAndSettle();
      final box = find.byType(TextField);
      await t.tap(box.first);
      await t.pump();
      t.view.viewInsets = const FakeViewPadding(bottom: 900);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(box.first).focusNode?.hasFocus ?? false,
        isTrue,
      );
      await t.enterText(box.first, 'walden');
      await t.pump();
      expect(find.text('walden'), findsOneWidget);
    },
  );
}
