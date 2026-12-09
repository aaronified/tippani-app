import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/connect_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

/// THE TIPPANI SERVER'S ADDRESS FORM (ADR-0078): Host, Port (optional), Use HTTPS, as the arr apps ask. What the app asks the
/// server is the same address it has always built, so each test reads the address the server was asked at.
void main() {
  late FakeServer server;
  late List<Uri> asked;
  late AppController controller;

  Future<void> show(WidgetTester t, {String? saved}) async {
    SharedPreferences.setMockInitialValues({'server_url': ?saved});
    server = FakeServer();
    asked = [];
    final settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    controller = AppController(
      settings,
      clientFactory: (base, token) {
        asked.add(base);
        return server.factory(base, token);
      },
    );
    await controller.load();
    await t.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ConnectScreen(controller: controller),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  String text(WidgetTester t, String label) =>
      t.widget<TextField>(field(label)).controller!.text;

  bool secure(WidgetTester t) =>
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('asks for host, port and HTTPS, and says a whole address can '
      'be pasted, in the form itself', (t) async {
    await show(t);
    expect(field('Host'), findsOneWidget);
    expect(field('Port (optional)'), findsOneWidget);
    expect(find.text('Use HTTPS'), findsOneWidget);
    expect(
      find.text(
        'You can paste a whole address here, such as https://abs.example.net '
        'or http://192.168.0.75:3015. The port and the switch fill in for you.',
      ),
      findsOneWidget,
    );
    expect(secure(t), isTrue);
  });

  testWidgets('HTTPS and no port asks https://host, as behind Caddy', (
    t,
  ) async {
    await show(t);
    await t.enterText(field('Host'), 'tippani.example.net');
    await t.tap(find.text('Check and connect'));
    await t.pumpAndSettle();
    expect(asked.first.toString(), 'https://tippani.example.net/api');
  });

  testWidgets('plain HTTP with a port asks http://host:port', (t) async {
    await show(t);
    await t.enterText(field('Host'), '192.168.0.75');
    await t.enterText(field('Port (optional)'), '3015');
    await t.tap(find.byType(SwitchListTile));
    await t.pump();
    await t.tap(find.text('Check and connect'));
    await t.pumpAndSettle();
    expect(asked.first.toString(), 'http://192.168.0.75:3015/api');
  });

  testWidgets('HTTPS can have a port too', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'nas');
    await t.enterText(field('Port (optional)'), '8443');
    await t.tap(find.text('Check and connect'));
    await t.pumpAndSettle();
    expect(asked.first.toString(), 'https://nas:8443/api');
  });

  testWidgets('pasting a whole address fills the port and the switch', (
    t,
  ) async {
    await show(t);
    await t.enterText(field('Host'), 'http://192.168.0.75:3015');
    await t.pump();
    expect(text(t, 'Host'), '192.168.0.75');
    expect(text(t, 'Port (optional)'), '3015');
    expect(secure(t), isFalse);
  });

  testWidgets('a saved server shows split into its fields', (t) async {
    await show(t, saved: 'http://192.168.0.75:3015');
    expect(text(t, 'Host'), '192.168.0.75');
    expect(text(t, 'Port (optional)'), '3015');
    expect(secure(t), isFalse);
  });

  testWidgets('a saved HTTPS server with no port shows an empty port', (
    t,
  ) async {
    await show(t, saved: 'https://quotes.example.org');
    expect(text(t, 'Host'), 'quotes.example.org');
    expect(text(t, 'Port (optional)'), '');
    expect(secure(t), isTrue);
  });

  testWidgets('nothing typed says it is not an address and asks nothing', (
    t,
  ) async {
    await show(t);
    await t.tap(find.text('Check and connect'));
    await t.pumpAndSettle();
    expect(find.textContaining('That is not an address'), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('a path the server lives under goes in the URL base', (t) async {
    await show(t);
    await t.enterText(field('Host'), 'https://home.example.net/tippani');
    await t.pump();
    expect(text(t, 'Host'), 'home.example.net');
    expect(text(t, 'URL base (optional)'), '/tippani');
    await t.tap(find.text('Check and connect'));
    await t.pumpAndSettle();
    expect(asked.first.toString(), 'https://home.example.net/tippani/api');
  });
}
