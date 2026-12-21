import 'dart:io';

import 'package:flutter/material.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/abs_cover.dart';
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/screens/listen/mini_player.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/icon_sizes.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

/// Looks at what is drawn, not at the source: every Icon on screen is found in the element tree, and the glyph it
/// paints is read from the text it builds (its size and its font). The owner's complaint was icons that look like
/// different sizes or weights next to each other; this fails when one is drawn at a size off the scale in
/// [IconSizes] or in a font other than Tabler.
const _fonts = {'Tabler', 'TablerFilled'};

/// Tabler's own names for the code points, so a failure says which icon it was.
final _names = () {
  final src = File('lib/theme/tabler.dart').readAsStringSync();
  final re = RegExp(r'static const IconData (\w+) = IconData\(0x([0-9a-f]+),');
  return {
    for (final m in re.allMatches(src))
      int.parse(m.group(2)!, radix: 16): m.group(1)!,
  };
}();

RichText? _glyph(Element e) {
  RichText? found;
  void walk(Element c) {
    if (found != null) return;
    if (c.widget is RichText) {
      found = c.widget as RichText;
      return;
    }
    c.visitChildren(walk);
  }

  e.visitChildren(walk);
  return found;
}

/// What is wrong with the icons on screen now: one line per icon drawn off the scale or in another font. A step of
/// the scale grows with the text it is drawn among (ADR-0127): at 150% text it is half as big again, and in the tab
/// bar, whose words Material holds to 130%, it is 130% as its words are.
List<String> _wrong() {
  final bad = <String>[];
  var seen = 0;
  void walk(Element e) {
    final w = e.widget;
    if (w is Icon && w.icon != null) {
      final glyph = _glyph(e);
      if (glyph != null) {
        seen++;
        final style = glyph.text.style;
        final size = style?.fontSize;
        final family = style?.fontFamily;
        // the cover placeholder of a book with no picture is art that scales with the cover, not a UI icon
        final art = e.findAncestorWidgetOfExactType<AbsCover>() != null;
        final name = _names[w.icon!.codePoint] ?? 'U+${w.icon!.codePoint}';
        final by = MediaQuery.maybeTextScalerOf(e)?.scale(1) ?? 1;
        final steps = [for (final s in IconSizes.all) s * by];
        if (!art && !steps.any((s) => (s - (size ?? 0)).abs() < 0.01)) {
          bad.add('$name drawn at $size dp, not on the scale times $by');
        }
        if (!_fonts.contains(family)) {
          bad.add('$name drawn in $family, not Tabler');
        }
      }
    }
    e.visitChildren(walk);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(walk);
  expect(seen, greaterThan(0), reason: 'the screen drew no icons at all');
  return bad;
}

void _onScale(String screen) {
  expect(_wrong(), isEmpty, reason: screen);
}

void main() {
  group('the app', () {
    testWidgets('the library, a work page, its menu and the settings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final c = AppController(store);
      final lib = MemoryLibrary();
      final walden = await lib.addWork(
        const WorkDraft(title: 'Walden', creator: 'Thoreau', language: 'en'),
      );
      await lib.addQuote(
        QuoteDraft(
          text: 'Simplify, simplify.',
          workId: walden.id,
          favorite: true,
          tags: ['life'],
        ),
      );
      await tester.pumpWidget(
        TippaniApp(
          controller: c,
          harness: Harness.fake(store, controller: c, library: lib),
        ),
      );
      await tester.pumpAndSettle();
      _onScale('the library');

      await tester.tap(find.text('Walden'));
      await tester.pumpAndSettle();
      _onScale('a work page');

      // a checked menu entry draws its mark in Tabler
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('work-order')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(WorkScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.byKey(const ValueKey('work-order')));
      await tester.pumpAndSettle();
      _onScale('a menu with a checked entry');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();
      _onScale('the settings');
    });
  });

  testWidgets('at 150% text every icon grows with the words, by the same '
      'factor', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    final lib = MemoryLibrary();
    final walden = await lib.addWork(
      const WorkDraft(title: 'Walden', creator: 'Thoreau', language: 'en'),
    );
    await lib.addQuote(
      QuoteDraft(
        text: 'Simplify, simplify.',
        workId: walden.id,
        tags: ['life'],
      ),
    );
    await tester.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(store, controller: c, library: lib),
      ),
    );
    await tester.pumpAndSettle();
    // the screen is at 150% text, so the scale it is checked against is too
    expect(
      MediaQuery.textScalerOf(tester.element(find.text('Walden').first))
          .scale(1),
      1.5,
    );
    _onScale('the library at 150% text');
    await tester.tap(find.text('Walden'));
    await tester.pumpAndSettle();
    _onScale('a work page at 150% text');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    _onScale('the settings at 150% text');
  });

  group('the player', () {
    late FakeListenBackend backend;
    late ListenKit kit;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final server = FakeAbs();
      backend = FakeListenBackend();
      final abs = (await connectedAbs(server, account: 'phone')).account;
      final player = ListenController(backend);
      final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
      await prefs.load();
      kit = ListenKit(abs: abs, player: player, prefs: prefs);
    });

    Future<void> show(WidgetTester t, Widget screen, Brightness b) async {
      t.view.physicalSize = const Size(800, 1700);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            theme: buildTheme(
              ColorScheme.fromSeed(seedColor: Colors.teal, brightness: b),
            ),
            home: screen,
          ),
        ),
      );
      backend.push(snapshotOf());
      await t.pump();
      await t.pump();
      addTearDown(() => t.pumpWidget(const SizedBox()));
    }

    for (final b in Brightness.values) {
      testWidgets('the full player, ${b.name}', (t) async {
        await show(t, PlayerScreen(kit: kit), b);
        _onScale('the player');
      });

      testWidgets('the mini player, ${b.name}', (t) async {
        await show(
          t,
          Scaffold(
            body: const SizedBox(),
            bottomNavigationBar: MiniPlayer(kit: kit),
          ),
          b,
        );
        _onScale('the mini player');
      });
    }

    testWidgets('the listening settings, with their drop-downs', (t) async {
      await show(t, ListenSettingsScreen(kit: kit), Brightness.dark);
      _onScale('the listening settings');
    });
  });
}
