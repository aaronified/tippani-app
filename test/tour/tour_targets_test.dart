import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tour/tour_store.dart';
import 'package:tippani/text/soft_breaks.dart';

import '../support/fake_abs.dart';
import '../support/fake_anthologies.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

// What a reader sees at each stop of the tour: the thing the card names is ringed and on the screen, and the card's
// buttons stay where they were. As in tour_test.dart, two keys of the tour's own are known (`tour-card`,
// `tour-spotlight`), because where a ring is drawn is geometry that nothing on the screen says in words.

/// A paired phone with everything the tour can point at, opened for the first time.
Future<void> open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool downloads = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final c = AppController(store, clientFactory: server.factory);
  await c.load();
  await c.pair('ABCD2345', 'My phone');
  await c.refresh();
  final account = (await tester.runAsync(() => connectedAbs(FakeAbs())))!
      .account;
  final player = ListenController(FakeListenBackend());
  final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
  await prefs.load();
  await tester.pumpWidget(
    TippaniApp(
      controller: c,
      harness: Harness.fake(
        store,
        controller: c,
        library: MemoryLibrary(),
        quiz: FakeQuiz(),
        anthologies: FakeAnthologies(),
        listen: downloads
            ? ListenKit(abs: account, player: player, prefs: prefs)
            : null,
        tour: const TourStore(),
        freshInstall: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
}

final card = find.byKey(const ValueKey('tour-card'));

Rect ring(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('tour-spotlight')));

Finder inCard(String text) =>
    find.descendant(of: card, matching: find.text(text));

/// Where [words] stand on the screen under the card.
Rect under(WidgetTester tester, String words) {
  final found = find.text(words).evaluate().where((e) {
    var inside = false;
    e.visitAncestorElements((a) {
      if (a.widget.key == const ValueKey('tour-card')) inside = true;
      return !inside;
    });
    return !inside;
  }).toList();
  expect(found, hasLength(1), reason: '"$words" on the screen, once');
  final box = found.single.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

Rect tab(WidgetTester tester, String words) => tester.getRect(
  find.descendant(of: find.byType(NavigationBar), matching: find.text(words)),
);

Future<void> press(WidgetTester tester, String label) async {
  await tester.tap(inCard(label));
  await tester.pumpAndSettle();
}

/// The stops after the welcome, each with where the thing it names is found.
final stops = <String, Rect Function(WidgetTester)>{
  'Add anything': (t) => t.getRect(find.byType(FloatingActionButton)),
  'Home': (t) => tab(t, 'Home'),
  'Boards': (t) => tab(t, 'Boards'),
  'Anthologies': (t) => under(t, 'Anthologies'),
  'Listen': (t) => tab(t, 'Listen'),
  'Your server': (t) => t.getRect(find.byType(BreakableText)),
  'Keeping in step': (t) => under(t, 'Sync now'),
  'Settings': (t) => tab(t, 'Settings'),
};

void main() {
  testWidgets('each stop rings the thing it names, and no two ring the same', (
    tester,
  ) async {
    await open(tester);
    expect(inCard('1 of 9'), findsOneWidget);
    final rings = <Rect>[];
    for (final MapEntry(key: title, value: thing) in stops.entries) {
      await press(tester, 'Next');
      expect(inCard(title), findsOneWidget, reason: title);
      expect(
        ring(tester).contains(thing(tester).center),
        isTrue,
        reason: '$title rings ${thing(tester)}, not ${ring(tester)}',
      );
      rings.add(ring(tester));
    }
    expect(rings.toSet(), hasLength(stops.length));
    expect(inCard('9 of 9'), findsOneWidget);
  });

  testWidgets('a ring stays on the screen, and on the tabs stays inside them', (
    tester,
  ) async {
    await open(tester);
    for (final title in stops.keys) {
      await press(tester, 'Next');
      final r = ring(tester);
      expect(r.left, greaterThanOrEqualTo(4), reason: title);
      expect(r.right, lessThanOrEqualTo(390 - 4), reason: title);
      if (['Home', 'Boards', 'Listen', 'Settings'].contains(title)) {
        final bar = tester.getRect(find.byType(NavigationBar)).deflate(3);
        expect(
          bar.expandToInclude(r),
          bar,
          reason: '$title: $r runs off the tabs $bar',
        );
      }
    }
  });

  testWidgets('Skip, Back and Next do not move from stop to stop', (
    tester,
  ) async {
    // a tall phone: the test font is far wider than the app's, and a card that cannot fit beside its ring has to move
    await open(tester, size: const Size(390, 1100));
    Rect button(String words) => tester.getRect(
      find.ancestor(
        of: inCard(words),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    final next = button('Next');
    final skip = button('Skip');
    // Skip at the start of the card under its words, Next at its end
    expect(skip.left, tester.getRect(inCard('Welcome to Tippani')).left);
    expect(tester.getRect(card).right - next.right, 20);
    for (final title in stops.keys) {
      await press(tester, 'Next');
      final last = inCard('Done').evaluate().isNotEmpty;
      final end = button(last ? 'Done' : 'Next');
      expect(end.right, next.right, reason: title);
      expect(end.center.dy, next.center.dy, reason: title);
      if (!last) expect(button('Skip'), skip, reason: title);
      expect(button('Back').right, lessThan(end.left), reason: title);
    }
  });

  testWidgets('where it is stands beside the title, not on a line of its own', (
    tester,
  ) async {
    await open(tester);
    final title = tester.getRect(inCard('Welcome to Tippani'));
    final count = tester.getRect(inCard('1 of 9'));
    expect(count.left, greaterThan(title.right));
    expect(count.center.dy, inInclusiveRange(title.top, title.bottom));
  });

  testWidgets(
    'on a small phone with large text the Settings rows are brought into view',
    (tester) async {
      await open(tester, size: const Size(360, 640), textScale: 1.5);
      for (final title in stops.keys) {
        await press(tester, 'Next');
        expect(tester.takeException(), isNull);
        if (title != 'Your server' && title != 'Keeping in step') continue;
        final r = ring(tester);
        expect(r.contains(stops[title]!(tester).center), isTrue, reason: title);
        expect(
          r.bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
          reason: '$title: $r is under the tabs',
        );
      }
    },
  );

  testWidgets('Take the tour from its page in Settings shows what it names', (
    tester,
  ) async {
    await open(tester);
    await press(tester, 'Skip');
    await openSettingsEntry(tester, 'Take the tour');
    // the page it was asked for on is put away, or it would cover every stop
    expect(find.text('Take the tour'), findsNothing);
    await press(tester, 'Next');
    final add = find.byType(FloatingActionButton);
    expect(ring(tester).contains(tester.getCenter(add)), isTrue);
  });

  testWidgets('the reader is put back on the Boards page they were on', (
    tester,
  ) async {
    await open(tester);
    await press(tester, 'Skip');
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next board'));
    await tester.pumpAndSettle();
    expect(find.text('Catalogue'), findsWidgets);
    await openSettingsEntry(tester, 'Take the tour');
    for (var i = 0; i < 12 && inCard('Done').evaluate().isEmpty; i++) {
      await press(tester, 'Next');
    }
    await press(tester, 'Done');
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catalogue'), findsOneWidget);
    expect(find.text('Anthologies'), findsNothing);
  });

  testWidgets('a phone with no Downloads tab has no stop for it', (
    tester,
  ) async {
    await open(tester, downloads: false);
    expect(inCard('1 of 8'), findsOneWidget);
    for (var i = 0; i < 12 && inCard('Done').evaluate().isEmpty; i++) {
      await press(tester, 'Next');
      expect(inCard('Downloads'), findsNothing);
    }
  });
}
