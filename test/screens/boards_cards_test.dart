import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/widgets/edge_fade_row.dart';
import 'package:tippani/widgets/floating_button.dart';

import '../support/fake_anthologies.dart';
import '../support/memory_library.dart';
import '../support/text_ink.dart';

// THE BOARDS' CARDS (issue #357): no button floats over a quote card's own buttons, a filter off the row's edge is
// hinted at, an occasion is written whole, names start in one line down the list and a search's hint is whole.

const _occasion = 'At the opening of a very long occasion name';

void main() {
  late MemoryLibrary lib;
  late FakeAnthologies anthologies;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
    anthologies = FakeAnthologies();
  });

  Future<void> quotes() async {
    await lib.addQuote(const QuoteDraft(text: 'Simplify.', tags: ['sea']));
    await lib.addQuote(
      const QuoteDraft(
        text: 'Where the mind is without fear.',
        speaker: 'Rabindranath Tagore',
        chapter: _occasion,
      ),
    );
  }

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(412, 915),
    double scale = 1,
    int board = 2,
  }) async {
    await t.runAsync(() async {
      // the test font draws every letter a full em wide, which no phone does
      final data = ByteData.sublistView(
        File('assets/fonts/Inter.ttf').readAsBytesSync(),
      );
      await (FontLoader(uiFont)..addFont(Future.value(data))).load();
    });
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          anthologies: anthologies,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Boards'),
      ),
    );
    await t.pumpAndSettle();
    for (var i = 0; i < board; i++) {
      await t.tap(find.byTooltip('Next board'));
      await t.pumpAndSettle();
    }
  }

  final top = find.byKey(const ValueKey('top-bar-unit'));
  Finder inTop(Finder f) => find.descendant(of: top, matching: f);
  final floating = find.byType(FloatingButton).hitTestable();

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 2.0),
    (const Size(412, 915), 1.0),
    (const Size(412, 915), 2.0),
  ]) {
    testWidgets(
      'nothing floats over the Quotes board\'s cards, and Add is in its top '
      '(${size.width.round()}x${size.height.round()}, text $scale)',
      (t) async {
        await quotes();
        await open(t, size: size, scale: scale);
        expect(floating, findsNothing);
        await t.tap(inTop(find.byTooltip('Add a quote')));
        await t.pumpAndSettle();
        expect(find.byType(QuoteFormScreen), findsOneWidget);
      },
    );
  }

  testWidgets('a Quotes board with no quote yet keeps Add at its foot, where '
      'its words point', (t) async {
    await open(t);
    expect(find.text('Add one with the button below.'), findsOneWidget);
    expect(floating, findsOneWidget);
    expect(inTop(find.byTooltip('Add a quote')), findsNothing);
  });

  testWidgets('a filter that finds no quote leaves Add in the top', (t) async {
    await quotes();
    await open(t);
    await t.tap(find.text('Favourites'));
    await t.pumpAndSettle();
    expect(find.byType(QuoteTile), findsNothing);
    expect(floating, findsNothing);
    expect(inTop(find.byTooltip('Add a quote')), findsOneWidget);
  });

  testWidgets('a Catalogue board showing quotes has Add in its top and its '
      'name whole at twice the text', (t) async {
    await quotes();
    await open(t, scale: 2, board: 1);
    expect(inTop(find.byTooltip('Add a film, show or game')), findsNothing);
    expect(floating, findsOneWidget);
    await t.enterText(find.byType(TextField), 'sea');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await t.tap(find.text('#sea'));
    await t.pumpAndSettle();
    expect(floating, findsNothing);
    expect(inTop(find.byTooltip('Add a quote')), findsOneWidget);
    expect(brokenWords(t, inTop(find.text('Catalogue'))), isEmpty);
    expect(linesOf(t, inTop(find.text('Catalogue'))), hasLength(1));
  });

  testWidgets('the Quotes filters fade into the last chip in sight, so the one '
      'past the edge is hinted at', (t) async {
    await quotes();
    await open(t);
    final words = find.text('Group by board');
    final row = find.ancestor(of: words, matching: find.byType(EdgeMask)).first;
    final mask = t.widget<EdgeMask>(row);
    expect(mask.after, isTrue);
    // the fade takes a couple of letters of the chip, not only the gap and the pill's round end after them
    final faded = t.getRect(words).right - (t.getRect(row).right - mask.fade);
    expect(faded, greaterThan(16));
  });

  testWidgets('a quote card writes the occasion whole at normal text', (
    t,
  ) async {
    await quotes();
    await open(t, size: const Size(360, 640));
    final where = find.textContaining(_occasion);
    // every letter of it is drawn, on however many lines that takes: two lines cut it at "occasion"
    expect(drawnLines(t, where).join(), contains(_occasion));
    expect(linesOf(t, where).length, greaterThan(2));
  });

  testWidgets('names start in one line down the quote cards', (t) async {
    await quotes();
    await open(t);
    expect(
      t.getRect(find.text('Rabindranath Tagore')).left,
      t.getRect(find.text('Note')).left,
    );
  });

  testWidgets('the Anthologies search says its whole hint on a small phone', (
    t,
  ) async {
    await anthologies.create('Sea poems', '');
    await open(t, size: const Size(360, 640), board: 3);
    final hint = t.renderObject<RenderParagraph>(
      find.text('Search anthologies by name'),
    );
    expect(
      hint.size.width,
      greaterThanOrEqualTo(hint.getMaxIntrinsicWidth(double.infinity) - 0.5),
    );
  });
}
