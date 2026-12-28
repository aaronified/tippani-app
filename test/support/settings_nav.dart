import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pages under Settings, and the way to each: the names pressed in turn from the Settings screen.
const _pages = [
  ['Library tools'],
  ['Listening'],
  ['Reading & review'],
  ['Look & language'],
  ['Connections'],
  ['Connections', 'Server and sync'],
  ['Connections', 'Server and sync', 'Disconnect this phone'],
  ['Account & alerts'],
  ['Backup, updates & help'],
  ['Server admin'],
];

final _tab = find.descendant(
  of: find.byType(NavigationBar),
  matching: find.text('Settings'),
);

/// The screens standing, the ones under the front one included.
int _pagesUp() => find.byType(Scaffold, skipOffstage: false).evaluate().length;

/// A page's own list, not the line a search field scrolls sideways.
Finder _down() => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

/// Presses the words [text] on the page in front, scrolling to them if need be; false where the page has none.
Future<bool> pressText(WidgetTester tester, String text) async {
  final f = find.text(text);
  if (f.evaluate().isEmpty) {
    final scroll = _down();
    if (scroll.evaluate().isNotEmpty) {
      try {
        await tester.scrollUntilVisible(f, 200, scrollable: scroll.last);
      } catch (_) {}
    }
  }
  if (f.evaluate().isEmpty) return false;
  // to the middle: at the top it would stand under the bar, which takes the press
  await Scrollable.ensureVisible(tester.element(f.first), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
  return true;
}

Future<void> _back(WidgetTester tester, int pages) async {
  for (var i = 0; i < pages; i++) {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }
}

/// Reaches [entry] the way a reader does: the Settings tab, then the page that holds it. A reader who does not know
/// where a row lives opens the pages in turn; this does the same.
Future<void> openSettingsEntry(WidgetTester tester, String entry) async {
  await tester.tap(_tab);
  await tester.pumpAndSettle();
  if (await pressText(tester, entry)) return;
  for (final path in _pages) {
    var opened = 0;
    var whole = true;
    for (final name in path) {
      final before = _pagesUp();
      // a name that opens nothing on this phone is a heading, not a way in
      if (!await pressText(tester, name) || _pagesUp() == before) {
        whole = false;
        break;
      }
      opened++;
    }
    if (whole && await pressText(tester, entry)) return;
    await _back(tester, opened);
  }
  throw TestFailure('No Settings page holds "$entry".');
}

/// Opens the Settings tab and then [page], when the screen offers it (a phone with no server is not offered every page,
/// and the test then looks at what is left on the first screen).
Future<void> openSettingsGroup(WidgetTester tester, String page) async {
  await tester.tap(_tab);
  await tester.pumpAndSettle();
  final path = _pages.firstWhere((p) => p.last == page, orElse: () => [page]);
  for (final name in path) {
    if (!await pressText(tester, name)) return;
  }
}

/// Does [name] on Settings > Connections > Server and sync, and comes back to the tabs.
Future<void> onServerPage(WidgetTester tester, String name) async {
  await openSettingsGroup(tester, 'Server and sync');
  await pressText(tester, name);
  await _back(tester, 2);
  // the first screen is left at its top, where the server's card is
  tester.state<ScrollableState>(_down().first).position.jumpTo(0);
  await tester.pumpAndSettle();
}
