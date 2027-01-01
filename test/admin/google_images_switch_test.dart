import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/admin_sources_screen.dart';

import '../support/fake_admin.dart';

/// The server's `google_scrape` setting reads Google's image results, so the switch for it on Metadata › Sources may
/// not speak of Google Books (A-291).
void main() {
  for (final language in ['en', 'bn']) {
    testWidgets('the switch says pictures, not Google Books ($language)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final before = Tr.current;
      addTearDown(() => Tr.current = before);
      final l10n = (await tester.runAsync(() async {
        final l = L10n(deviceLanguage: language)..use(language);
        await l.loaded;
        return l;
      }))!;
      Tr.current = l10n;
      await tester.pumpWidget(
        L10nScope(
          l10n: l10n,
          child: MaterialApp(home: AdminSourcesScreen(service: FakeAdmin())),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byType(SwitchListTile);
      expect(row, findsOneWidget);
      final said = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .join(' ');
      expect(said, isNot(anyOf(contains('Books'), contains('বুকস'))));
      expect(said, contains(language == 'bn' ? 'ছবি' : 'image results'));
    });
  }
}
