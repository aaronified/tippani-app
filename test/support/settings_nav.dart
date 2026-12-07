import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _categories = [
  'Library',
  'Sync and devices',
  'Preferences',
  'Audiobooks and voice',
  'Look',
  'Administration',
  'About and updates',
];

final _tab = find.descendant(
  of: find.byType(NavigationBar),
  matching: find.text('Settings'),
);

/// Reaches [entry] the way a reader does: the Settings tab, then the group that holds it. Settings is a hub of a few
/// groups now, so a reader who does not know where a row lives opens them in turn; this does the same.
Future<void> openSettingsEntry(WidgetTester tester, String entry) async {
  await tester.tap(_tab);
  await tester.pumpAndSettle();
  Future<bool> tapIfPresent() async {
    final f = find.text(entry);
    if (f.evaluate().isEmpty) {
      final scroll = find.byType(Scrollable);
      if (scroll.evaluate().isNotEmpty) {
        try {
          await tester.scrollUntilVisible(f, 200, scrollable: scroll.first);
        } catch (_) {}
      }
    }
    if (f.evaluate().isEmpty) return false;
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
    return true;
  }

  if (find.text(entry).evaluate().isNotEmpty && await tapIfPresent()) return;
  for (final c in _categories) {
    final row = find.text(c);
    if (row.evaluate().isEmpty) continue;
    await tester.ensureVisible(row.first);
    await tester.pumpAndSettle();
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    if (await tapIfPresent()) return;
    await tester.pageBack();
    await tester.pumpAndSettle();
  }
  throw TestFailure('No Settings group holds "$entry".');
}

/// Opens the Settings tab and then [group], when the screen offers it (a phone with no server is offered none of the
/// server's groups, and the test then looks at what is left on the hub).
Future<void> openSettingsGroup(WidgetTester tester, String group) async {
  await tester.tap(_tab);
  await tester.pumpAndSettle();
  final row = find.text(group);
  if (row.evaluate().isEmpty) return;
  await tester.ensureVisible(row.first);
  await tester.pumpAndSettle();
  await tester.tap(row.first);
  await tester.pumpAndSettle();
}
