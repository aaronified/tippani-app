import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/material_surface.dart';

import '../support/memory_library.dart';
import '../support/settings_nav.dart';

// ABOUT AND LICENCES IS THE APP'S OWN PAGE (ADR-0166). A reader opens Settings, then Backup, updates and help, then
// About and licences, and reads a page in the app's own bar under the row's own name, with each package on a card
// that opens on its licence. This knows the words on the screen; its setup registers one licence with the framework,
// as a package does.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'About and licences opens in the app\'s own bar under its own name, and a package opens on its licence',
    (t) async {
      t.view.physicalSize = const Size(412, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      LicenseRegistry.addLicense(
        () => Stream.value(
          const LicenseEntryWithLineBreaks([
            'a_test_package',
          ], 'Permission is granted to read this sentence.'),
        ),
      );
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store);
      await c.load();
      await t.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(store, controller: c, library: MemoryLibrary()),
        ),
      );
      await t.pumpAndSettle();
      await openSettingsGroup(t, 'Backup, updates & help');
      await t.tap(find.text('About and licences'));
      await t.pumpAndSettle();

      // the app's bar, with the name that was pressed; the framework's page is spelled "Licenses" and has neither
      expect(
        find.descendant(
          of: find.byType(ShellAppBar),
          matching: find.text('About and licences'),
        ),
        findsOneWidget,
      );
      expect(find.text('Licenses'), findsNothing);

      final package = find.text('a_test_package');
      await t.scrollUntilVisible(
        package,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('1 licence'), findsWidgets);
      expect(find.textContaining('Permission is granted'), findsNothing);
      await t.tap(package);
      await t.pumpAndSettle();
      expect(
        find.text('Permission is granted to read this sentence.'),
        findsOneWidget,
      );
    },
  );
}
