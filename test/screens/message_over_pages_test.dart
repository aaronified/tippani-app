import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/capture/page_adjuster.dart';
import 'package:tippani/detail/image_viewer.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/quiz/quiz.dart';
import 'package:tippani/screens/adjust_screen.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/screens/quiz_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/widgets/message_bar.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_quiz.dart';
import '../support/fake_tippani.dart';

// A message standing on a page with a foot lies over nothing a reader presses (#406). Each page is opened under the
// app's messenger on a small phone, a message is raised on it, and what is at its foot is looked for clear of the bar.

class _Adjuster implements PageAdjuster {
  @override
  Future<PageGuess> analyse(String path) async => const PageGuess(
    width: 300,
    height: 400,
    angle: 0,
    crop: Rect.fromLTRB(0.1, 0.1, 0.9, 0.9),
  );

  @override
  Future<String> render(String path, double angle, Rect crop) async => path;
}

void main() {
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    final connected = await connectedAbs(FakeAbs(), account: 'phone');
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
  });

  Future<void> show(WidgetTester t, Widget screen) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          // the app's theme: its message bar floats over the foot of the page
          theme: buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown)),
          builder: (context, child) => AppMessenger(child: child!),
          home: screen,
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Finder bar() => find.descendant(
    of: find.byType(SnackBar),
    matching: find.byType(Material),
  );

  /// Raises a message on the page that holds [on], as long as the app's longer ones and with their Undo.
  Future<void> message(WidgetTester t, Finder on) async {
    ScaffoldMessenger.of(t.element(on)).showSnackBar(
      SnackBar(
        content: const Text(
          'The quote was deleted from this phone, and will be from the server.',
        ),
        action: SnackBarAction(label: 'Undo', onPressed: () {}),
      ),
    );
    await t.pumpAndSettle();
    expect(bar(), findsWidgets);
  }

  void clear(WidgetTester t, Finder part) {
    expect(
      t.getRect(part).bottom,
      lessThanOrEqualTo(t.getRect(bar().first).top),
      reason: '$part',
    );
  }

  testWidgets('the quiz scrolls its last button clear of a message', (t) async {
    await show(
      t,
      QuizScreen(
        service: FakeQuiz(
          practiceCards: [
            QuizCard(
              kind: 'book',
              id: 1,
              direction: 'flip',
              quote: List.filled(60, 'I went to the woods.').join(' '),
              title: 'Walden',
            ),
          ],
        ),
        mode: QuizMode.practice,
      ),
    );
    await t.pumpAndSettle();
    await message(t, find.text('Show me', skipOffstage: false));
    await t.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await t.pumpAndSettle();
    clear(t, find.text('Show me'));
  });

  testWidgets('the picture adjuster keeps its buttons over a message', (
    t,
  ) async {
    await show(
      t,
      AdjustScreen(imagePath: '/no/page.jpg', adjuster: _Adjuster()),
    );
    await t.pumpAndSettle();
    await message(t, find.text('Use this'));
    clear(t, find.text('Use this'));
    clear(t, find.text('Use as is'));
  });

  testWidgets('the image viewer keeps its actions over a message', (t) async {
    await show(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showImageViewer(
              context,
              image: const SizedBox(width: 100, height: 100),
              title: 'Portrait',
              actions: [ViewerAction('Change picture', () async {})],
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await message(t, find.text('Change picture'));
    clear(t, find.text('Change picture'));
  });

  testWidgets('the full player keeps its transport over a message', (t) async {
    await show(t, PlayerScreen(kit: kit));
    backend.push(snapshotOf());
    await t.pump();
    await t.pump();
    await message(t, find.byTooltip('Pause'));
    clear(t, find.byTooltip('Pause'));
    clear(t, find.text('10 s').first);
  });

  testWidgets('a bookmark made in the player\'s sheet says so where it can be '
      'seen', (t) async {
    await show(t, PlayerScreen(kit: kit));
    backend.push(snapshotOf());
    await t.pump();
    await t.pump();
    await t.tap(find.byTooltip('Your bookmarks'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Create bookmark at'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Create bookmark'));
    await t.pumpAndSettle();
    expect(find.text('Bookmark added.').hitTestable(), findsOneWidget);
  });
}
