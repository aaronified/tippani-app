// Games and studios in the statistics breakdown (issue #424). A newer server (after 3.23.3) lists a game under `games` and its
// studio under `studios`, no longer among the films and directors; an older server sends neither.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/tools/server_tools.dart';

class _Tools implements ServerTools {
  _Tools(this.data);
  final LibraryStats data;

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

Map<String, Object?> _kind(String name) => {
  'count': 1,
  'top': [
    {'name': name, 'works': 1, 'quotes': 2, 'unseen': 2},
  ],
};

Future<void> _show(WidgetTester t, Map<String, Object?> breakdown) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: StatsScreen(
        tools: _Tools(LibraryStats.fromJson({'breakdown': breakdown})),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

void main() {
  testWidgets('games and studios are listed where the server sends them', (
    t,
  ) async {
    await _show(t, {
      'films': _kind('Casablanca'),
      'games': _kind('Disco Elysium'),
      'directors': _kind('Michael Curtiz'),
      'studios': _kind('ZA/UM'),
    });
    await t.tap(_chip('Games'));
    await t.pumpAndSettle();
    expect(find.text('Disco Elysium'), findsOneWidget);
    expect(find.text('Casablanca'), findsNothing);
    await t.tap(_chip('Studios'));
    await t.pumpAndSettle();
    expect(find.text('ZA/UM'), findsOneWidget);
    expect(find.text('Michael Curtiz'), findsNothing);
  });

  testWidgets('an older server, which sends neither, offers neither', (
    t,
  ) async {
    await _show(t, {
      'films': _kind('Disco Elysium'),
      'directors': _kind('ZA/UM'),
    });
    expect(_chip('Films'), findsOneWidget);
    expect(_chip('Directors'), findsOneWidget);
    expect(_chip('Games'), findsNothing);
    expect(_chip('Studios'), findsNothing);
  });
}
