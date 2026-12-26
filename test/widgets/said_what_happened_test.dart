// After the reader has something fetched or looked up, the app says what came of it: what was filled, that nothing
// new was found, or why it could not be done (issue 454). The reader presses a person's page as they would; setup
// knows the server's routes for a person's record and its fetch.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

/// The page of a person the server has, whose fetch [answers] as given: the fields it fills, or a refusal.
Future<FakeServer> _open(
  WidgetTester tester, {
  Map<String, Object?> fills = const {},
  String? refuses,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FakeServer();
  server.personDetails[3] = {
    'id': 3,
    'name': 'David Reich',
    'kinds': ['author'],
    'aliases': <String>[],
    'credits': <Object>[],
    'roles': <Object>[],
    'lines': <Object>[],
  };
  server.extra = (r, path) async {
    if (r.method != 'POST' || path != '/people/id/3/fetch') return null;
    final headers = {'content-type': 'application/json'};
    if (refuses != null) {
      return http.Response(
        jsonEncode({'error': refuses}),
        502,
        headers: headers,
      );
    }
    server.personDetails[3] = {...server.personDetails[3]!, ...fills};
    return http.Response(
      jsonEncode({'person': server.personDetails[3], 'links': {}}),
      200,
      headers: headers,
    );
  };
  final c = (await tester.runAsync(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final c = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
      clientFactory: server.factory,
    );
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    return c;
  }))!;
  await tester.pumpWidget(
    PeopleServiceScope(
      service: PairedPeopleService(c),
      child: MaterialApp(
        home: PersonScreen(id: 3, name: 'David Reich', onFilter: (_) {}),
      ),
    ),
  );
  await _settle(tester);
  return server;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _lookUp(WidgetTester tester) async {
  final look = find.text('Look up portrait and details');
  await tester.ensureVisible(look);
  await tester.pumpAndSettle();
  await tester.tap(look);
  await _settle(tester);
}

Finder _said(String words) =>
    find.descendant(of: find.byType(SnackBar), matching: find.text(words));

void main() {
  testWidgets('a fetch that fills fields names them', (tester) async {
    await _open(tester, fills: {'born': '1974', 'bio': 'A geneticist.'});
    await _lookUp(tester);
    expect(_said('Fetched: Born, About'), findsOneWidget);
  });

  testWidgets('a fetch that fills nothing says so, each time it is asked', (
    tester,
  ) async {
    await _open(tester);
    await _lookUp(tester);
    expect(_said('Nothing new found'), findsOneWidget);
    // the message goes, and the same press brings it back
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(_said('Nothing new found'), findsNothing);
    await _lookUp(tester);
    expect(_said('Nothing new found'), findsOneWidget);
  });

  testWidgets('a fetch the server cannot do says why', (tester) async {
    await _open(tester, refuses: 'Open Library is not answering.');
    await _lookUp(tester);
    expect(
      _said("Couldn't fetch: Open Library is not answering"),
      findsOneWidget,
    );
  });
}
