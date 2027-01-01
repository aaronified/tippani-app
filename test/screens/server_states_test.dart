import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sources/sources_service.dart';
import 'package:tippani/tools/koreader_service.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/settings_nav.dart';
import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

// PAIRING, OFFLINE AND OLD-SERVER STATES (issue #337, ADR-0138). The reader opens the app on a phone whose link to its
// server is in one of those states, reads what each screen says and presses what it offers. The fake server is the
// world. Setup pairs the phone through the controller where the state needs it (the form has tests of its own), and
// gives the Audiobooks page an account that was connected: what an unpaired phone was last told.

const _offline = 'Offline. Showing what is saved on this phone.';
const _needsPairing = 'Pair this phone with your server to use this.';

void main() {
  late FakeServer server;

  Future<AppController> open(
    WidgetTester t, {
    void Function(FakeServer s)? world,
    bool pair = false,
    bool revoked = false,
    bool server_ = true,
    String url = 'https://q.example.org',
    Size size = const Size(412, 915),
    double text = 1,
    FakeQuiz? quiz,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({if (server_) 'server_url': url});
    server = FakeServer()..upToDate();
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    if (pair || revoked) {
      await AppController(
        store,
        clientFactory: server.factory,
      ).pair('ABCD2345', 'My phone');
    }
    if (revoked) server.tokenValid = false;
    world?.call(server);
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    final lib = MemoryLibrary();
    final work = await lib.addWork(const WorkDraft(title: 'Moby-Dick'));
    await lib.addQuote(QuoteDraft(text: 'Call me Ishmael.', workId: work.id));
    final abs = FakeAbs();
    final account = (await t.runAsync(() => connectedAbs(abs)))!.account;
    final player = ListenController(FakeListenBackend());
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          quiz: quiz,
          listen: ListenKit(abs: account, player: player, prefs: prefs),
          sources: PairedSourcesService(c),
          metadata: PairedMetadataService(c),
          peopleConsole: PairedPeopleConsole(c),
          tools: PairedServerTools(c),
          koreader: PairedKoreader(c),
        ),
      ),
    );
    await t.pumpAndSettle();
    return c;
  }

  Future<void> tab(WidgetTester t, String label) async {
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await t.pumpAndSettle();
  }

  /// Presses [f], scrolling to it first where it is not already under the finger.
  Future<void> press(WidgetTester t, Finder f) async {
    if (f.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
    }
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> settingsPage(WidgetTester t, String label) =>
      openSettingsGroup(t, label);

  group('a page that could not be read (A-101)', () {
    for (final (group, row, path, title) in const [
      (
        'Listening',
        'Server’s speech models',
        '/models/speech',
        'Could not read the speech models.',
      ),
      (
        'Connections',
        'Audiobookshelf',
        '/integrations/abs',
        'Could not read the connection.',
      ),
      (
        'Connections',
        'Grimmory',
        '/integrations/grimmory',
        'Could not read the connection.',
      ),
      (
        'Connections',
        'E-readers',
        '/koreader/setup',
        'Could not read the setup.',
      ),
    ]) {
      testWidgets('$row says what, then why, in the middle of the page, with '
          'Try again and the server\'s words behind Details', (t) async {
        await open(
          t,
          pair: true,
          world: (s) => s
            ..admin = true
            ..extra = (r, p) async =>
                p == path ? s.json({'error': 'boom'}, 500) : null,
        );
        await settingsPage(t, group);
        if (group == 'Listening') await pressText(t, 'Clips into words');
        await pressText(t, row);

        expect(t.getCenter(find.text(title)).dx, closeTo(412 / 2, 1));
        expect(t.getCenter(find.text(title)).dy, greaterThan(915 / 4));
        expect(find.text('The server could not do that.'), findsOneWidget);
        expect(find.text('boom'), findsNothing);
        await press(t, find.text('Details'));
        expect(find.text('boom'), findsOneWidget);

        int asked() =>
            server.requests.where((r) => r.url.path.endsWith(path)).length;
        final before = asked();
        await press(t, find.text('Try again'));
        expect(asked(), greaterThan(before));
      });
    }
  });

  testWidgets('a translation setting that could not be read says what, then '
      'why, on its row, with Try again and the server\'s words behind '
      'Details', (t) async {
    const path = '/admin/translate';
    await open(
      t,
      pair: true,
      world: (s) => s
        ..admin = true
        ..extra = (r, p) async =>
            p == path ? s.json({'error': 'boom'}, 500) : null,
    );
    await settingsPage(t, 'Server admin');
    expect(
      find.text('Could not read the translation settings.'),
      findsOneWidget,
    );
    expect(find.text('The server could not do that.'), findsOneWidget);
    expect(find.text('boom'), findsNothing);
    await press(t, find.text('Details'));
    expect(find.text('boom'), findsOneWidget);

    int asked() =>
        server.requests.where((r) => r.url.path.endsWith(path)).length;
    final before = asked();
    await press(t, find.text('Try again'));
    expect(asked(), greaterThan(before));
  });

  testWidgets('on an old server every greyed row names the same release, in '
      'words that can be read (A-122)', (t) async {
    await open(
      t,
      pair: true,
      world: (s) => s
        ..version = '3.6.2'
        ..revision = 9
        ..features.clear(),
    );
    final words = find.text('Update your Tippani server to 3.19 or newer.');
    void readable() => expect(
      t.renderObject<RenderParagraph>(words.first).text.style?.color,
      isNot(Theme.of(t.element(words.first)).disabledColor),
    );
    await settingsPage(t, 'Connections');
    expect(words, findsNWidgets(3));
    readable();
    await t.pageBack();
    await t.pumpAndSettle();
    await settingsPage(t, 'Listening');
    await pressText(t, 'Clips into words');
    expect(words, findsOneWidget);
    readable();
  });

  testWidgets('Paired devices puts this phone first and Unpair every device '
      'last, saying this phone goes too (A-102)', (t) async {
    await open(t, pair: true);
    await settingsPage(t, 'Server and sync');
    await pressText(t, 'Paired devices');

    double top(String words) => t.getTopLeft(find.text(words)).dy;
    expect(top('This phone'), lessThan(top('Old tablet')));
    expect(top('Unpair every device'), greaterThan(top('Old tablet')));
    expect(
      top('This phone is unpaired too.'),
      greaterThan(top('Unpair every device')),
    );
  });

  testWidgets(
    'unpaired, Servers and sync offers to pair, before forgetting the '
    'server (A-116)',
    (t) async {
      await open(t);
      await settingsPage(t, 'Server and sync');
      final pair = find.widgetWithText(FilledButton, 'Pair this phone');
      expect(
        t.getTopLeft(pair).dy,
        lessThan(t.getTopLeft(find.text('Disconnect this phone')).dy),
      );
      await press(t, pair);
      expect(find.text('Pairing code'), findsOneWidget);
    },
  );

  group('a phone that is not paired (A-117)', () {
    testWidgets('Home says so and offers to pair', (t) async {
      await open(t, quiz: FakeQuiz());
      expect(
        find.text('This phone is not paired with your server.'),
        findsOneWidget,
      );
      await press(t, find.text('Pair this phone'));
      expect(find.text('Pairing code'), findsOneWidget);
    });

    testWidgets('a phone with no server at all is told nothing of pairing on '
        'Home', (t) async {
      await open(t, server_: false, quiz: FakeQuiz());
      expect(find.textContaining('paired'), findsNothing);
      expect(find.text('Pair this phone'), findsNothing);
    });

    testWidgets('the rows only the server can answer are greyed, readably, and '
        'open nothing', (t) async {
      await open(t, size: const Size(412, 2400));
      await settingsPage(t, 'Library tools');
      expect(find.text(_needsPairing), findsNWidgets(5));
      for (final title in [
        'Source files',
        'People and characters',
        'Missing details',
        'Statistics',
        'Bin',
      ]) {
        final row = find.ancestor(
          of: find.text(title),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: row, matching: find.text(_needsPairing)),
          findsOneWidget,
          reason: title,
        );
        await press(t, find.text(title));
        expect(find.text('Library tools'), findsOneWidget, reason: title);
        expect(find.text(title), findsOneWidget, reason: title);
      }
      final words = t.renderObject<RenderParagraph>(
        find.text(_needsPairing).first,
      );
      expect(
        words.text.style?.color,
        isNot(Theme.of(t.element(find.text('Bin'))).disabledColor),
      );
    });

    testWidgets('paired, those rows open', (t) async {
      await open(t, pair: true, size: const Size(412, 2400));
      await settingsPage(t, 'Library tools');
      expect(find.text(_needsPairing), findsNothing);
      await press(t, find.text('Bin'));
      expect(find.text('Library tools'), findsNothing);
    });

    testWidgets('Audiobooks does not say it is connected through the server, '
        'and offers to pair', (t) async {
      await open(t);
      await tab(t, 'Listen');
      expect(find.textContaining('through your Tippani server'), findsNothing);
      expect(find.text('Browse audiobooks'), findsNothing);
      expect(
        find.text('Pair this phone with your server to use Audiobookshelf.'),
        findsOneWidget,
      );
      await press(t, find.text('Pair this phone'));
      expect(find.text('Pairing code'), findsOneWidget);
    });
  });

  group('a phone the server unpaired (A-123)', () {
    testWidgets(
      'the Server card says so and its button pairs; nothing asks the '
      'reader to try again',
      (t) async {
        await open(t, revoked: true);
        await tab(t, 'Settings');
        expect(find.text('This phone is no longer paired.'), findsOneWidget);
        expect(find.text('Pair this phone'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        expect(find.text('Check again'), findsNothing);
        await press(t, find.widgetWithText(FilledButton, 'Pair this phone'));
        expect(find.text('Pairing code'), findsOneWidget);
      },
    );

    testWidgets('a refused sign-in is a sentence, without the server\'s raw '
        'words', (t) async {
      await open(
        t,
        world: (s) => s.extra = (r, p) async => p == '/capabilities'
            ? s.json({'error': 'not logged in'}, 401)
            : null,
      );
      await tab(t, 'Settings');
      expect(find.text('The server refused the sign-in.'), findsOneWidget);
      expect(find.textContaining('not logged in'), findsNothing);
    });

    testWidgets('a long address never breaks inside its port number', (
      t,
    ) async {
      const url = 'https://tippani.a-long-name.home.example.org:8443/apps';
      await open(t, url: url, size: const Size(360, 900), text: 1.5);
      await tab(t, 'Settings');
      final line = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(url),
          matching: find.byType(RichText),
          matchRoot: true,
        ),
      );
      final drawn = line.text.toPlainText();
      final at = drawn.indexOf('8443');
      final boxes = line.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + 4),
      );
      expect({for (final b in boxes) b.top}, hasLength(1));
    });
  });

  group('offline (A-118)', () {
    testWidgets('Home says it shows what is saved, and Try again brings the '
        'server back', (t) async {
      await open(
        t,
        pair: true,
        quiz: FakeQuiz(),
        world: (s) => s.unreachable = true,
      );
      expect(find.text(_offline), findsOneWidget);
      server.unreachable = false;
      await press(t, find.text('Try again'));
      expect(find.text(_offline), findsNothing);
    });

    testWidgets('a quote\'s popup says it too', (t) async {
      await open(
        t,
        pair: true,
        world: (s) => s.unreachable = true,
        size: const Size(412, 2400),
      );
      await tab(t, 'Boards');
      await press(t, find.text('Moby-Dick'));
      await press(t, find.textContaining('Call me Ishmael.').last);
      // the page under the popups is not on screen: what is found is what the top popup says
      expect(find.text(_offline).hitTestable(), findsOneWidget);
    });
  });

  group('the pairing form (A-119)', () {
    testWidgets(
      'Pair is off until a code is typed, the form of a code is shown, '
      'and no characters are counted',
      (t) async {
        final handle = t.ensureSemantics();
        await open(t);
        await tab(t, 'Settings');
        await press(t, find.text('Pair this phone'));

        expect(find.text('Like 7K2M9QXD'), findsOneWidget);
        expect(find.textContaining('/64'), findsNothing);
        final pair = find.bySemanticsLabel('Pair');
        expect(
          t.getSemantics(pair),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
        final asked = server.requests.length;
        await press(t, find.text('Pair'));
        expect(server.requests.length, asked);
        expect(find.text('Pairing code'), findsOneWidget);

        await t.enterText(
          find.widgetWithText(TextField, 'Pairing code'),
          'ABCD2345',
        );
        await t.pumpAndSettle();
        expect(
          t.getSemantics(pair),
          isSemantics(isButton: true, isEnabled: true),
        );
        await press(t, find.text('Pair'));
        expect(find.text('Pairing code'), findsNothing);
        handle.dispose();
      },
    );

    testWidgets('a code of the wrong form is refused on the field itself, '
        'and the server is not asked', (t) async {
      final handle = t.ensureSemantics();
      await open(t);
      await tab(t, 'Settings');
      await press(t, find.text('Pair this phone'));
      // the refusal takes the sample's place under the field, and is what a screen reader says of the field
      const said = 'A code is 8 letters and numbers, like 7K2M9QXD.';
      final field = find.widgetWithText(TextField, 'Pairing code');
      expect(find.text(said), findsNothing);
      expect(t.getSemantics(field), isSemantics(isTextField: true, hint: ''));

      await t.enterText(find.widgetWithText(TextField, 'Pairing code'), 'nope');
      await t.pumpAndSettle();
      final asked = server.requests.length;
      await press(t, find.text('Pair'));
      expect(server.requests.length, asked);
      expect(find.text(said), findsOneWidget);
      expect(find.text('Like 7K2M9QXD'), findsNothing);
      expect(t.getSemantics(field), isSemantics(hint: said));
      handle.dispose();
    });
  });
}
