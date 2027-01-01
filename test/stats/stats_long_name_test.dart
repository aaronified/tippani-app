import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/tools/server_tools.dart';

// A LONG NAME BESIDE A FACE. The reader opens Statistics and reads the name of the person they favourited most;
// with a face to its left a long one ran down the tile a word to a line. This knows what is on the screen and where;
// its setup is the statistics the server would send.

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

const _long = 'Gabriel José de la Concordia García Márquez of Aracataca';

Future<void> _show(WidgetTester tester, String person) async {
  late L10n l10n;
  await tester.runAsync(() async {
    // the test font draws every letter a full em wide, which no phone does
    final data = ByteData.sublistView(
      File('assets/fonts/Inter.ttf').readAsBytesSync(),
    );
    await (FontLoader(uiFont)..addFont(Future.value(data))).load();
    l10n = L10n(deviceLanguage: 'en')..use('en');
  });
  tester.view.physicalSize = const Size(412, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(ThemeChoice().schemes(null, null).$1),
      builder: (context, child) => L10nScope(l10n: l10n, child: child!),
      home: StatsScreen(
        tools: _Tools(
          LibraryStats.fromJson({
            'annotations': 40,
            'most_annotated': {'id': 1, 'title': 'Walden', 'count': 30},
            'favourite_person': {'id': 0, 'title': person, 'count': 12},
          }),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a long name has the tile\'s width under the face, and is not '
      'set a word to a line beside it', (tester) async {
    await _show(tester, _long);
    final name = find.text(_long);
    final tile = find.ancestor(of: name, matching: find.byType(InkWell)).first;
    final face = find.descendant(of: tile, matching: find.byType(CircleAvatar));
    expect(
      tester.getRect(face.first).bottom,
      lessThanOrEqualTo(tester.getRect(name).top),
      reason: 'the face is above the name',
    );
    final line = tester
        .widget<Text>(name)
        .style!
        .fontSize!; // a line is about 1.4 of it
    expect(tester.getRect(name).height, lessThan(line * 1.5 * 4));
  });

  testWidgets('a short name still stands beside the face', (tester) async {
    await _show(tester, 'Henry Thoreau');
    final name = find.text('Henry Thoreau');
    final tile = find.ancestor(of: name, matching: find.byType(InkWell)).first;
    final face = tester.getRect(
      find.descendant(of: tile, matching: find.byType(CircleAvatar)).first,
    );
    expect(face.right, lessThanOrEqualTo(tester.getRect(name).left));
  });
}
