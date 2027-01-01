// App colours, Preferences and Statistics (issues #387 and #389): a second press while a photo is read changes
// nothing, and two Bengali headings say what they head.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/capture/photo_source.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/screens/theme_colours_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/fake_server.dart';
import '../support/fake_tools.dart';
import '../support/memory_library.dart';

class _SlowPhotos implements PhotoSource {
  @override
  Future<String?> choose() => Completer<String?>().future;
  @override
  Future<String?> take() => Completer<String?>().future;
}

Future<L10n> _bengali(WidgetTester t) async {
  final bn = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: 'bn')..use('bn');
    await l.loaded;
    return l;
  }))!;
  Tr.current = bn;
  addTearDown(() => Tr.current = null);
  return bn;
}

void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 3600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('"From a photo" pressed again while a photo is read keeps the '
      'colours in force', (t) async {
    _tall(t);
    SharedPreferences.setMockInitialValues({});
    final choice = ThemeChoice(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    );
    // an earlier photo, then a palette
    await choice.useSeed(const Color(0xFF2E7D32));
    await choice.choose('indigo');
    await t.pumpWidget(
      MaterialApp(
        home: ThemeColoursScreen(choice: choice, photos: _SlowPhotos()),
      ),
    );
    await t.tap(find.text('From a photo'));
    await t.pump();
    await t.tap(find.text('From a photo'));
    await t.pump();
    expect(choice.source, 'indigo');
  });

  testWidgets('in Bengali the Reading group of Preferences is not headed '
      '"reading in progress"', (t) async {
    _tall(t);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: FakeServer().factory);
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    final bn = await _bengali(t);
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          prefs: PairedPreferences(c, store),
          l10n: bn,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(NavigationDestination).last);
    await t.pumpAndSettle();
    await t.tap(find.text(bn.tr('app.hub.reading')));
    await t.pumpAndSettle();
    expect(find.text('পড়া ও ঝালাই'), findsOneWidget);
    expect(find.text('পড়া চলছে'), findsNothing);
  });

  StatsScreen stats() => StatsScreen(
    tools: FakeTools()
      ..statsToShow = LibraryStats.fromJson({'annotations': 4, 'books': 2}),
  );

  testWidgets('in Bengali the books figure is headed "books", not "no '
      'grouping"', (t) async {
    _tall(t);
    final bn = await _bengali(t);
    await t.pumpWidget(
      L10nScope(
        l10n: bn,
        child: MaterialApp(home: stats()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('বই'), findsWidgets);
    expect(find.text('ভাগ নেই'), findsNothing);
  });
}
