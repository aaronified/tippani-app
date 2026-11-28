import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/abs_screen.dart';
import 'package:tippani/screens/libraries_screen.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';

void main() {
  late FakeAbs server;
  late AbsAccount abs;
  late ListenKit kit;

  setUp(() {
    server = FakeAbs();
    abs = AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: server.client,
    );
    kit = ListenKit(
      abs: abs,
      player: ListenController(FakeListenBackend()),
      prefs: ListenPrefs(),
    );
  });

  // tall, so the whole form is built: a list builds only what is in view
  Future<void> show(WidgetTester t, Widget screen) async {
    await t.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(home: screen),
      ),
    );
  }

  testWidgets('checks the address, then signs in with a password', (t) async {
    await show(t, AbsScreen(abs: abs));
    await t.enterText(find.byType(TextField).first, 'abs.example');
    await t.tap(find.text('Check the server'));
    await t.pumpAndSettle();
    expect(find.text('Audiobookshelf 2.37.2'), findsOneWidget);
    expect(find.text('Login with Authelia'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Username'), 'test');
    await t.enterText(find.widgetWithText(TextField, 'Password'), '1234');
    await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await t.pumpAndSettle();
    expect(abs.signedIn, isTrue);
    expect(find.text('Signed in as test'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('a wrong password says so in words', (t) async {
    await show(t, AbsScreen(abs: abs));
    await t.enterText(find.byType(TextField).first, 'abs.example');
    await t.tap(find.text('Check the server'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Username'), 'test');
    await t.enterText(find.widgetWithText(TextField, 'Password'), 'nope');
    await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await t.pumpAndSettle();
    expect(abs.signedIn, isFalse);
    expect(
      find.text('The username or password was not accepted.'),
      findsOneWidget,
    );
  });

  testWidgets('plain http to a public host is refused in words', (t) async {
    await show(t, AbsScreen(abs: abs));
    await t.enterText(find.byType(TextField).first, 'http://abs.example.org');
    await t.tap(find.text('Check the server'));
    await t.pumpAndSettle();
    expect(find.textContaining('plain http'), findsOneWidget);
    expect(server.calls, isEmpty);
  });

  testWidgets('the browser button opens the identity provider', (t) async {
    Uri? opened;
    await show(
      t,
      AbsScreen(
        abs: abs,
        openBrowser: (u) async {
          opened = u;
          return true;
        },
      ),
    );
    await t.enterText(find.byType(TextField).first, 'abs.example');
    await t.tap(find.text('Check the server'));
    await t.pumpAndSettle();
    await t.tap(find.text('Login with Authelia'));
    await t.pumpAndSettle();
    expect(opened?.host, 'au.example');
    expect(find.textContaining('Finish signing in'), findsOneWidget);
  });

  testWidgets('sign out returns to the form', (t) async {
    await abs.signInWithPassword('https://abs.example', 'test', '1234');
    await show(t, AbsScreen(abs: abs));
    expect(find.text('Signed in as test'), findsOneWidget);
    await t.tap(find.text('Sign out'));
    await t.pumpAndSettle();
    expect(abs.signedIn, isFalse);
    expect(find.text('Check the server'), findsOneWidget);
  });

  testWidgets('the Audiobookshelf tab asks to sign in, then lists what to do', (
    t,
  ) async {
    await show(t, Scaffold(body: AbsTab(kit: kit)));
    expect(find.text('Check the server'), findsOneWidget);
    expect(find.textContaining('Downloads'), findsOneWidget);
    expect(find.textContaining('Bookmarks'), findsOneWidget);
    await abs.signInWithPassword('https://abs.example', 'test', '1234');
    await t.pumpAndSettle();
    expect(find.text('Signed in as test'), findsOneWidget);
    expect(find.text('Open your library'), findsOneWidget);
  });

  test('every failure has words', () {
    for (final f in AbsFailure.values) {
      expect(absProblemToken(AbsException(f)), startsWith('app.listen.'));
    }
    for (final r in AbsRefusal.values) {
      expect(absProblemToken(AbsRefused(r)), startsWith('app.listen.'));
    }
  });
}
