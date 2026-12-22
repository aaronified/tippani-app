import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_quiz.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';

// THE SERVER GONE IS SAID WHERE THE READER LOOKS (ADR-0122, issue #251): a quiet strip at the top of Home and the
// boards while the phone cannot reach the server, or the server answers with failures; the reader can put it away
// until the next time it is lost; the way back is one toast; and the Settings card never says "Connected" over reads
// that fail. A fake server that fails and then recovers; the reader opens tabs, reads, presses Try again and the ✕.
//
// Setup pairs the phone through the controller (the pairing form is not under test) and switches the fake server's
// `unreachable` and `refuseReadsWith`, which is the world, not the journey.

const _unreachable =
    'This phone cannot reach the server. What you see is what is on this phone.';
const _failing =
    'The server is answering with errors. What you see is what is on this phone.';
const _back = 'Back online. The server is answering again.';

void main() {
  late FakeServer server;

  /// The app opening on a phone paired before, over a server in the state [world] leaves it.
  Future<void> open(
    WidgetTester t, {
    void Function(FakeServer s)? world,
    bool home = false,
    double text = 1,
  }) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer();
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    // a server as new as the app knows of, so "Connected" is what the card says once nothing is wrong (ADR-0123)
    server.upToDate();
    await AppController(
      store,
      clientFactory: server.factory,
    ).pair('ABCD2345', 'My phone');
    world?.call(server);
    final c = AppController(store, clientFactory: server.factory);
    await c.load();
    final lib = MemoryLibrary();
    await lib.addWork(const WorkDraft(title: 'Moby-Dick'));
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: lib,
          quiz: home ? FakeQuiz() : null,
        ),
      ),
    );
    await t.pumpAndSettle();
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

  testWidgets('with the server gone, the boards say so and that what shows is '
      'the phone\'s; the note can be put away', (t) async {
    await open(t, world: (s) => s.unreachable = true);
    await tab(t, 'Boards');
    expect(find.text(_unreachable), findsOneWidget);
    expect(find.text('Moby-Dick'), findsOneWidget);
    await t.tap(find.byTooltip('Hide this note'));
    await t.pumpAndSettle();
    expect(find.text(_unreachable), findsNothing);
    expect(find.text('Moby-Dick'), findsOneWidget);
  });

  testWidgets('Home says it too, at its top', (t) async {
    await open(t, world: (s) => s.unreachable = true, home: true);
    expect(find.text(_unreachable), findsOneWidget);
  });

  testWidgets('at 150% text the note wraps and the page still starts under '
      'the top, not behind it', (t) async {
    await open(t, world: (s) => s.unreachable = true, home: true, text: 1.5);
    final note = t.getRect(find.text(_unreachable));
    expect(note.height, greaterThan(60), reason: 'it wraps, not clips');
    // nothing of the page at rest begins above the foot of the note
    final behind = [
      for (final e in find.byType(Text).evaluate())
        if ((e.widget as Text).data != _unreachable &&
            (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy <
                note.bottom)
          (e.widget as Text).data,
    ];
    expect(behind, isEmpty);
  });

  testWidgets('the way back is one toast, and the note goes; put away, it '
      'comes back the next time the server is lost', (t) async {
    await open(t, world: (s) => s.unreachable = true);
    await tab(t, 'Boards');
    await t.tap(find.byTooltip('Hide this note'));
    await t.pumpAndSettle();

    server.unreachable = false;
    await tab(t, 'Settings');
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text(_back), findsOneWidget);
    expect(find.text('Connected (version 3.22.0).'), findsOneWidget);
    await tab(t, 'Boards');
    expect(find.text(_unreachable), findsNothing);

    // lost again: the note is back, though it was put away last time
    server.unreachable = true;
    await tab(t, 'Settings');
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    await tab(t, 'Boards');
    expect(find.text(_unreachable), findsOneWidget);
  });

  testWidgets('a server that never went away draws no note and says nothing '
      'of coming back', (t) async {
    await open(t);
    await tab(t, 'Boards');
    expect(find.text(_unreachable), findsNothing);
    await tab(t, 'Settings');
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(find.text(_back), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  /// Settings, Servers and sync, Sync with server, Sync now; and back to Settings.
  Future<void> syncByHand(WidgetTester t) async {
    await tab(t, 'Settings');
    await t.tap(find.text('Servers and sync'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sync with server'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sync now'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
  }

  testWidgets('a server whose reads all fail is not "Connected": the card says '
      'so in the danger colour, with Try again, and the boards say it too', (
    t,
  ) async {
    await open(t, world: (s) => s.refuseReadsWith = 500);
    await syncByHand(t);
    expect(find.textContaining('Connected'), findsNothing);
    final line = t.widget<Text>(find.text(_failing));
    final red = Theme.of(t.element(find.text(_failing))).colorScheme.error;
    expect(line.style?.color, red);
    await tab(t, 'Boards');
    expect(find.text(_failing), findsOneWidget);

    server.refuseReadsWith = null;
    await tab(t, 'Settings');
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text(_back), findsOneWidget);
    expect(find.text('Connected (version 3.22.0).'), findsOneWidget);
    expect(find.text(_failing), findsNothing);
  });
}
