import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/text_ink.dart';

class _Tools implements ServerTools {
  _Tools(this.data);
  LibraryStats data;

  @override
  bool get available => true;
  @override
  Future<Bin> bin() async => const Bin(30, []);
  @override
  Future<void> restore(int id) async {}
  @override
  Future<void> deleteForever(int id) async {}
  @override
  Future<void> emptyBin() async {}
  @override
  Future<LibraryStats> stats() async => data;
}

Map<String, Object?> _tally(String name, int quotes) => {
  'name': name,
  'works': 12,
  'quotes': quotes,
  'remembered': quotes ~/ 3,
  'forgetting': quotes ~/ 4,
  'probably_forgotten': quotes ~/ 5,
  'unseen': 1,
};

/// A library with something in every section, and counts in the thousands.
LibraryStats _stats() => LibraryStats.fromJson({
  'annotations': 12345,
  'books': 1200,
  'films': 30,
  'shows': 1,
  'favorites': 999,
  'tags': 77,
  'anthologies': 3,
  'first_saved': '2026-01-02',
  'busiest_month': {'month': '2026-11', 'count': 4321},
  'colors': {'yellow': 90000, 'blue': 8, 'orange': 40, 'purple': 7},
  'daily_activity': [
    {'date': '2026-01-02', 'count': 3},
  ],
  'daily_quiz': [
    {'date': '2026-01-02', 'count': 2, 'got': 1},
  ],
  'daily_practice': [
    {'date': '2026-01-02', 'count': 2},
  ],
  'recall': {
    'reviewed': 2000,
    'avg_half_life': 3.5,
    'streak': 1,
    'longest_streak': 400,
    'states': {
      'total': 12345,
      'remembered': 12000,
      'forgetting': 5,
      'probably_forgotten': 3,
      'unseen': 28,
    },
  },
  'most_annotated': {'id': 1, 'title': 'Walden', 'count': 3000},
  'most_quoted': {
    'id': 2,
    'title': 'The Long and Winding Chronicle of Winter',
    'count': 3000,
  },
  'favourite_person': {'id': 0, 'title': 'Henry Thoreau', 'count': 100},
  'timeline': [
    {'year': 1854, 'works': 1, 'quotes': 12000},
    {'year': 1999, 'works': 1, 'quotes': 1},
  ],
  'breakdown': {
    'authors': {
      'count': 1234,
      'top': [_tally('Henry David Thoreau', 10000), _tally('Woolf', 10)],
    },
    'people': {
      'count': 1,
      'top': [_tally('Thoreau', 30)],
      'most_remembered': _tally('Thoreau', 30),
    },
  },
  'top_tags': [
    {'name': 'life', 'count': 3000},
  ],
});

/// The whole screen at a phone's [width], in the app's own theme and face, tall enough that every section is built.
Future<void> _show(
  WidgetTester tester, {
  _Tools? tools,
  double width = 360,
  double scale = 1,
  String language = 'en',
}) async {
  late L10n l10n;
  await tester.runAsync(() async {
    // the test font draws every letter a full em wide, which no phone does
    final data = ByteData.sublistView(
      File('assets/fonts/Inter.ttf').readAsBytesSync(),
    );
    await (FontLoader(uiFont)..addFont(Future.value(data))).load();
    l10n = L10n(deviceLanguage: language)..use(language);
    // the bundled Bengali is read from the assets
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  tester.view.physicalSize = Size(width, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(scale);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(ThemeChoice().schemes(null, null).$1),
      builder: (context, child) => L10nScope(
        l10n: l10n,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child!,
        ),
      ),
      home: StatsScreen(tools: tools ?? _Tools(_stats())),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final language in ['en', 'bn']) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('on a small phone at ${(scale * 100).round()}% text in '
          '$language nothing spills and no word is broken', (tester) async {
        await _show(tester, scale: scale, language: language);
        if (language == 'bn') expect(find.text('Memory'), findsNothing);
        expect(tester.takeException(), isNull);
        expect(brokenWords(tester, find.byType(StatsScreen)), isEmpty);
      });
    }
  }

  testWidgets('the Memory tiles stand two to a row on a small phone, across '
      'the whole card', (tester) async {
    await _show(tester);
    Rect tile(String label) => tester.getRect(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );
    final remembered = tile('Remembered');
    final forgetting = tile('Forgetting');
    expect(forgetting.top, remembered.top);
    expect(forgetting.left, greaterThan(remembered.right));
    // knows that the section is a card with 16 round its contents: the tiles reach both sides of it
    final card = tester.getRect(
      find.ancestor(of: find.text('Memory'), matching: find.byType(Card)).first,
    );
    expect(remembered.left, card.left + 16);
    expect(forgetting.right, card.right - 16);
  });

  testWidgets('at large text a colour keeps a bar long enough to compare, '
      'under its name where there is no room beside it', (tester) async {
    await _show(tester, scale: 2);
    for (final bar in find.byType(LinearProgressIndicator).evaluate()) {
      expect((bar.renderObject! as RenderBox).size.width, greaterThan(80));
    }
  });

  testWidgets('a title that grows on a refresh is given the room it needs', (
    tester,
  ) async {
    // one highlight, so its tile has the row to itself
    LibraryStats quoting(String title) => LibraryStats.fromJson({
      'annotations': 4,
      'most_quoted': {'id': 1, 'title': title, 'count': 3},
    });
    final tools = _Tools(quoting('Walden'));
    await _show(tester, tools: tools);
    final long = 'The Long and Winding Chronicle of Winter ' * 3;
    tools.data = quoting(long);
    // the pull that refreshes: on a screen this tall a finger would have to travel a quarter of it
    tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final title = find.text(long);
    final tile = find.ancestor(of: title, matching: find.byType(InkWell)).first;
    expect(
      tester.getRect(tile).bottom,
      greaterThan(tester.getRect(title).bottom),
    );
  });
}
