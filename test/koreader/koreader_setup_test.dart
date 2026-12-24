import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/settings_nav.dart';

/// SETTING UP A KOREADER (ADR-0098): the reader opens Settings > Servers and sync > KOReader, makes a code, reads where
/// to type it, and watches the steps tick as the server hears them. It knows the Settings tab and the row's name, what is
/// on the screen, and what the stand-in server was asked; its setup names the stand-in's KOReader routes and fields.
void main() {
  Future<FakeServer> open(
    WidgetTester t, {
    List<String> features = const ['koreader-setup', 'koreader-shelf'],
    bool pair = true,
  }) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer()..features.addAll(features);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    if (pair) await c.pair('ABCD2345', 'My phone');
    await c.refresh();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          koreader: PairedKoreader(c),
        ),
      ),
    );
    await t.pumpAndSettle();
    return server;
  }

  Finder ticked(String step) => find.descendant(
    of: find.ancestor(of: find.text(step), matching: find.byType(Row)).first,
    matching: find.byIcon(Ti.circleCheck),
  );

  testWidgets('the row is in Servers and sync and opens the setup, which shows '
      'the address and the menu path', (t) async {
    await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(find.text('KOReader and Readest'), findsWidgets);
    expect(find.text('https://q.example.org'), findsOneWidget);
    expect(find.text('Tools > Tippani > Pair with Tippani'), findsOneWidget);
    expect(find.byKey(const ValueKey('koreader-code')), findsNothing);
  });

  testWidgets('Make a pairing code shows the code and when it stops working', (
    t,
  ) async {
    final server = await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    await t.tap(find.text('Make a pairing code'));
    await t.pumpAndSettle();
    expect(find.text('KO-4821'), findsOneWidget);
    expect(find.text('Works until 12 December 2026, 10:15'), findsOneWidget);
    expect(server.koreaderMinted, 1);
  });

  testWidgets('Make a Readest password shows what Readest asks for, and the '
      'server now has a device called Readest', (t) async {
    final server = await open(
      t,
      features: ['koreader-setup', 'koreader-shelf', 'kosync'],
    );
    server.koreaderNextCode = 'RDST-001';
    server.code = 'RDST-001';
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(find.byKey(const ValueKey('readest-password')), findsNothing);
    await t.ensureVisible(find.byKey(const ValueKey('readest-make')));
    await t.tap(find.byKey(const ValueKey('readest-make')));
    await t.pumpAndSettle();
    expect(find.text('https://q.example.org/api/kosync'), findsOneWidget);
    expect(find.text(server.username), findsOneWidget);
    expect(find.text('tok-1234'), findsOneWidget);
    expect(server.devices.map((d) => d['name']), contains('Readest'));
  });

  testWidgets('a server without kosync offers no Readest password', (t) async {
    await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(find.byKey(const ValueKey('readest-make')), findsNothing);
  });

  testWidgets('a code is made only when the button is pressed', (t) async {
    final server = await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(server.koreaderMinted, 0);
  });

  testWidgets('Check again ticks the steps the server has heard (the rest wait '
      'on a clock, not an empty ring), and lists the devices with when they '
      'were last seen', (t) async {
    final server = await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(ticked('Paired'), findsNothing);
    // a step not heard yet waits; it is not an empty ring that reads as a choice
    expect(find.byIcon(Ti.circle), findsNothing);
    expect(find.byIcon(Ti.clock), findsNWidgets(4));
    expect(find.text('No KOReader has paired yet.'), findsOneWidget);
    server.koreaderSteps['paired'] = true;
    server.koreaderSteps['connected'] = true;
    server.koreaderDevices.add({
      'id': 11,
      'name': 'Kobo Libra',
      'created_at': '2026-12-12 09:00:00',
      'last_seen_at': '2026-12-12 09:30:00',
    });
    server.koreaderShelves[11] = [3, 4];
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(ticked('Paired'), findsOneWidget);
    expect(ticked('Connected'), findsOneWidget);
    expect(ticked('Reading progress sent'), findsNothing);
    expect(find.text('Kobo Libra'), findsOneWidget);
    expect(
      find.text('Last seen 12 December 2026, 09:30 · 2 books on its shelf'),
      findsOneWidget,
    );
  });

  testWidgets('pulling the page down asks again', (t) async {
    final server = await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    server.koreaderSteps['notes_sent'] = true;
    await t.fling(find.byType(ListView), const Offset(0, 1200), 1000);
    await t.pumpAndSettle();
    expect(ticked('Notes sent'), findsOneWidget);
  });

  testWidgets('nothing asks the server again on its own while the page is '
      'open', (t) async {
    final server = await open(t);
    await openSettingsEntry(t, 'KOReader and Readest');
    final before = server.requests.length;
    await t.pump(const Duration(hours: 1));
    await t.pumpAndSettle();
    expect(server.requests.length, before);
  });

  testWidgets('a server without the setup says to update it and is not asked', (
    t,
  ) async {
    final server = await open(t, features: const []);
    await openSettingsEntry(t, 'KOReader and Readest');
    expect(
      find.text('Update your Tippani server to 3.19 or newer.'),
      findsWidgets,
    );
    expect(server.paths.where((p) => p.contains('/koreader/')), isEmpty);
  });

  testWidgets('a phone that is not paired has no KOReader row', (t) async {
    await open(t, pair: false);
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('KOReader and Readest'), findsNothing);
  });

  testWidgets('the setup is numbered steps in cards, and a step not heard of '
      'says Not yet', (t) async {
    final server = await open(
      t,
      features: ['koreader-setup', 'koreader-shelf', 'kosync'],
    );
    await openSettingsEntry(t, 'KOReader and Readest');
    for (final heading in [
      'KOREADER SETUP',
      'WHAT THE SERVER HAS HEARD',
      'YOUR KOREADER DEVICES',
      'READEST',
    ]) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsOneWidget, reason: 'step $n');
    }
    expect(find.text('Not yet'), findsNWidgets(4));
    expect(find.text('Done'), findsNothing);
    expect(
      t.getTopLeft(find.byIcon(Ti.refresh)).dx,
      t.getTopLeft(find.byIcon(Ti.clock).first).dx,
      reason: 'Check again starts where the steps do',
    );
    server.koreaderSteps['paired'] = true;
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Not yet'), findsNWidgets(3));
  });
}
