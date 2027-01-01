import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/quiz/quiz.dart';
import 'package:tippani/screens/quiz_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

import '../support/fake_preferences.dart';
import '../support/fake_quiz.dart';

QuizCard _choice({
  String direction = 'source',
  List<String> options = const ['Walden', 'Moby-Dick', 'Emma'],
  int answer = 0,
}) => QuizCard(
  kind: 'book',
  id: 7,
  direction: direction,
  quote: 'Simplify, simplify.',
  title: 'Walden',
  author: 'Henry David Thoreau',
  year: 1854,
  options: options,
  answer: answer,
  meta: [
    for (var i = 0; i < options.length; i++)
      QuizOption(
        source: options[i],
        creator: 'Someone $i',
        year: 1800 + i,
        itemKind: i == answer ? '' : 'book',
        itemId: i == answer ? 0 : 100 + i,
      ),
  ],
);

QuizCard _cloze() => const QuizCard(
  kind: 'book',
  id: 8,
  direction: 'cloze',
  quote: 'I went to the $clozeBlank because I wished to live deliberately.',
  title: 'Walden',
);

QuizCard _flip() => const QuizCard(
  kind: 'screen',
  id: 9,
  direction: 'flip',
  quote: 'Here is looking at you, kid.',
  title: 'Casablanca',
  mediaType: 'movie',
);

/// The app above the quiz, with "Confirm each answer" on unless [confirm] says otherwise (null: an account that
/// has never touched the switch).
Widget _app(Widget home, {ThemeData? theme, bool? confirm = true}) =>
    MaterialApp(
      theme: theme,
      builder: (context, child) => PrefsScope(
        source: FakePreferences({'srSubmit': ?confirm}),
        child: child!,
      ),
      home: home,
    );

Future<void> _open(
  WidgetTester tester,
  FakeQuiz quiz,
  QuizMode mode, {
  bool? confirm = true,
}) async {
  await tester.pumpWidget(
    _app(
      QuizScreen(key: UniqueKey(), service: quiz, mode: mode),
      confirm: confirm,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a wrong choice is sent as forgot, marked, and the other quotes are reported seen',
    (tester) async {
      final quiz = FakeQuiz(deck: QuizDeck(items: [_choice()], quota: 8));
      await _open(tester, quiz, QuizMode.daily);

      expect(find.text('WHICH BOOK IS THIS QUOTE FROM?'), findsOneWidget);
      expect(find.text('Simplify, simplify.'), findsOneWidget);
      // nothing is sent, and the answer is not shown, until one is chosen and submitted
      expect(find.text('Choose an answer'), findsOneWidget);
      await tester.tap(find.text('Emma'));
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      expect(quiz.answers, hasLength(1));
      expect(quiz.answers.single.result, 'forgot');
      expect(quiz.answers.single.mode, 'daily');
      expect(quiz.answers.single.id, 7);
      expect(find.text('not quite'), findsOneWidget);
      // after the grade the options say where they are from
      expect(find.text('Someone 1 · 1801'), findsOneWidget);
      expect(quiz.seenCalls, ['book/101', 'book/102']);
      expect(find.text('Finish'), findsOneWidget);
    },
  );

  testWidgets('a long quote scrolls inside its card and leaves the answers on '
      'the screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final long = QuizCard(
      kind: 'book',
      id: 7,
      direction: 'source',
      quote: 'It was a bright cold day in April. ' * 40,
      title: 'Walden',
      options: const ['Walden', 'Moby-Dick', 'Emma'],
      answer: 0,
    );
    final quiz = FakeQuiz(deck: QuizDeck(items: [long]));
    await _open(tester, quiz, QuizMode.daily);
    for (final option in ['Walden', 'Moby-Dick', 'Emma']) {
      expect(
        tester.getRect(find.text(option)).bottom,
        lessThan(860 - 80),
        reason: '$option is below the fold',
      );
    }
    // the rest of the quote is still there, a scroll away inside the card
    await tester.drag(
      find.textContaining('bright cold day'),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Emma')).bottom, lessThan(860));
  });

  for (final b in Brightness.values) {
    testWidgets('after a wrong answer the right one is green and the wrong '
        'one red, in $b', (tester) async {
      final quiz = FakeQuiz(deck: QuizDeck(items: [_choice()]));
      await tester.pumpWidget(
        _app(
          QuizScreen(service: quiz, mode: QuizMode.daily),
          theme: buildTheme(
            ColorScheme.fromSeed(
              seedColor: const Color(0xFFB4482D),
              brightness: b,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Emma'));
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      double hue(String option) => HSLColor.fromColor(
        tester
            .widget<Material>(
              find
                  .ancestor(
                    of: find.text(option).first,
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color!,
      ).hue;
      expect(hue('Walden'), inInclusiveRange(80, 170), reason: 'right');
      expect(hue('Emma'), isNot(inInclusiveRange(60, 190)), reason: 'wrong');
    });
  }

  ThemeData themed(Brightness b) => buildTheme(
    ColorScheme.fromSeed(seedColor: const Color(0xFFB4482D), brightness: b),
  );

  Future<void> openOn(
    WidgetTester tester,
    Size size,
    double textScale,
    QuizCard card, {
    Brightness brightness = Brightness.dark,
    QuizMode mode = QuizMode.daily,
    bool confirm = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    // the phone's status and gesture bars take their share of the height
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 34);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      _app(
        QuizScreen(
          service: FakeQuiz(
            deck: QuizDeck(items: [card]),
            practiceCards: [card],
          ),
          mode: mode,
        ),
        theme: themed(brightness),
        confirm: confirm,
      ),
    );
    await tester.pumpAndSettle();
  }

  QuizCard longCard() => QuizCard(
    kind: 'book',
    id: 7,
    direction: 'source',
    quote: 'It was a bright cold day in April. ' * 40,
    title: 'Walden',
    // short, so each is one line in the test font too
    options: const ['Dorian Gray', 'Walden', 'Middlemarch', 'Karamazov'],
    answer: 1,
  );

  Material tile(WidgetTester tester, String option) => tester.widget<Material>(
    find.ancestor(of: find.text(option), matching: find.byType(Material)).first,
  );

  for (final b in Brightness.values) {
    testWidgets('an answer has an edge that shows against the page, in $b', (
      tester,
    ) async {
      await openOn(tester, const Size(412, 860), 1, _choice(), brightness: b);
      final side = (tile(tester, 'Emma').shape! as RoundedRectangleBorder).side;
      expect(side.style, BorderStyle.solid);
      expect(side.color, themed(b).colorScheme.outlineVariant);
    });
  }

  for (final size in const [Size(412, 860), Size(360, 640)]) {
    testWidgets('a long quote leaves all four answers above the button, at '
        '${size.width}', (tester) async {
      await openOn(tester, size, 1, longCard());
      final bar = tester.getRect(find.byType(FilledButton)).top;
      for (final option in longCard().options) {
        expect(
          tester.getRect(find.text(option)).bottom,
          lessThan(bar - 8),
          reason: option,
        );
      }
    });
  }

  testWidgets('answers that cannot all fit fade out where the page goes on', (
    tester,
  ) async {
    await openOn(tester, const Size(360, 640), 1.5, longCard());
    final mask = tester.widget<EdgeMask>(
      find
          .ancestor(
            of: find.text('Dorian Gray'),
            matching: find.byType(EdgeMask),
          )
          .first,
    );
    expect(mask.after, isTrue);
    await tester.ensureVisible(find.text('Karamazov'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karamazov'));
    await tester.pump();
    expect(find.text('Submit'), findsOneWidget);
  });

  testWidgets('the quote does not move when a turned card shows its source', (
    tester,
  ) async {
    await openOn(
      tester,
      const Size(412, 860),
      1,
      QuizCard(
        kind: 'book',
        id: 7,
        direction: 'flip',
        quote: 'It was a bright cold day in April. ' * 40,
        title: 'Walden',
      ),
      mode: QuizMode.practice,
    );
    final words = find.textContaining('bright cold day');
    Rect box() => tester.getRect(
      find
          .ancestor(of: words, matching: find.byType(SingleChildScrollView))
          .first,
    );
    final before = box();
    await tester.tap(find.text('Show me'));
    await tester.pumpAndSettle();
    expect(find.text('Got it'), findsOneWidget);
    expect(box(), before);
  });

  testWidgets('the right choice is sent as got', (tester) async {
    final quiz = FakeQuiz(deck: QuizDeck(items: [_choice()]));
    await _open(tester, quiz, QuizMode.daily);
    await tester.tap(find.text('Walden').first);
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(quiz.answers.single.result, 'got');
    expect(find.text('correct'), findsOneWidget);
  });

  testWidgets(
    'a typed blank goes to the server, which grades it and says what was missing',
    (tester) async {
      final quiz = FakeQuiz(deck: QuizDeck(items: [_cloze()]))
        ..reply = (a) => AnswerOutcome(
          result: a.attempt == 'woods' ? 'got' : 'forgot',
          answer: 'woods',
        );
      await _open(tester, quiz, QuizMode.daily);

      expect(find.text('FILL IN THE BLANK'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'meadow');
      await tester.pump();
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();

      expect(quiz.answers.single.attempt, 'meadow');
      expect(find.text('not quite'), findsOneWidget);
      expect(find.text('woods'), findsOneWidget);
      expect(find.text('what you wrote: meadow'), findsOneWidget);
    },
  );

  testWidgets('a typed blank made offline is kept to be marked', (
    tester,
  ) async {
    final quiz = FakeQuiz(deck: QuizDeck(items: [_cloze()]))
      ..reply = (_) => null;
    await _open(tester, quiz, QuizMode.daily);
    await tester.enterText(find.byType(TextField), 'woods');
    await tester.pump();
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    expect(find.text('kept, to be marked'), findsOneWidget);
    expect(find.text('correct'), findsNothing);
    expect(find.text('not quite'), findsNothing);
  });

  testWidgets(
    'practice: flip, mark yourself, skip, and the round ends with a score',
    (tester) async {
      final quiz = FakeQuiz(practiceCards: [_flip(), _choice()]);
      await _open(tester, quiz, QuizMode.practice);

      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Got it'), findsNothing);
      await tester.tap(find.text('Show me'));
      await tester.pump();
      expect(find.text('Casablanca'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(quiz.answers.single.result, 'got');
      expect(quiz.answers.single.mode, 'practice');
      expect(find.text('recalled'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(quiz.answers.last.result, 'skip');
      // skipping the last card ends the round
      expect(find.text('Round finished.'), findsOneWidget);
      expect(find.text('1 recalled · 0 missed · 1 skipped'), findsOneWidget);
      expect(find.text('Another round'), findsOneWidget);
    },
  );

  testWidgets(
    'an empty deck says there is nothing due, and a failure says why',
    (tester) async {
      await _open(tester, FakeQuiz(), QuizMode.daily);
      expect(find.text('Nothing due today.'), findsOneWidget);

      final broken = FakeQuiz()
        ..fail = const QuizException('The server could not be reached.');
      await _open(tester, broken, QuizMode.daily);
      expect(find.text('Could not load the cards.'), findsOneWidget);
      expect(find.text('The server could not be reached.'), findsOneWidget);
    },
  );

  for (final off in const [false, null]) {
    final how = off == null ? 'never touched' : 'off';
    for (final direction in const [
      'source',
      'quote',
      'speaker',
      'author',
      'cloze-mcq',
    ]) {
      testWidgets('confirm each answer $how: a tap answers a $direction '
          'question', (tester) async {
        final quiz = FakeQuiz(
          deck: QuizDeck(items: [_choice(direction: direction)]),
        );
        await _open(tester, quiz, QuizMode.daily, confirm: off);
        expect(find.text('Submit'), findsNothing);
        expect(find.text('Choose an answer'), findsNothing);
        await tester.tap(find.text('Emma').first);
        await tester.pumpAndSettle();

        expect(quiz.answers.single.result, 'forgot');
        expect(find.text('not quite'), findsOneWidget);
        expect(find.text('Submit'), findsNothing);
        expect(find.text('Finish'), findsOneWidget);
      });
    }
  }

  testWidgets('confirm each answer off: a second tap changes nothing, and '
      'practice can still skip before the first', (tester) async {
    final quiz = FakeQuiz(practiceCards: [_choice(), _choice()]);
    await _open(tester, quiz, QuizMode.practice, confirm: false);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(quiz.answers.single.result, 'skip');
    final answer = tester.getCenter(find.text('Walden').first);
    // twice before the screen is drawn again
    await tester.tapAt(answer);
    await tester.tapAt(answer);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma').first);
    await tester.pumpAndSettle();

    expect(quiz.answers.map((a) => a.result), ['skip', 'got']);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('confirm each answer off and no server: a tap is kept and '
      'marked on the phone', (tester) async {
    final quiz = FakeQuiz(deck: QuizDeck(items: [_choice()]))
      ..reply = (_) => null;
    await _open(tester, quiz, QuizMode.daily, confirm: false);
    await tester.tap(find.text('Walden').first);
    await tester.pumpAndSettle();
    expect(quiz.answers.single.result, 'got');
    expect(find.text('correct'), findsOneWidget);
    expect(find.textContaining('kept on this phone'), findsOneWidget);
  });

  testWidgets('confirm each answer off: a typed blank and a turned card '
      'still take their own presses', (tester) async {
    final quiz = FakeQuiz(practiceCards: [_cloze(), _flip()]);
    await _open(tester, quiz, QuizMode.practice, confirm: false);
    await tester.enterText(find.byType(TextField), 'woods');
    await tester.pumpAndSettle();
    expect(quiz.answers, isEmpty);
    await tester.tap(find.text('Check'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show me'));
    await tester.pumpAndSettle();
    expect(quiz.answers, hasLength(1));
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(quiz.answers.last.result, 'got');
  });

  testWidgets('confirm each answer off: the quote and the answers hold still '
      'when the tap is marked', (tester) async {
    await openOn(tester, const Size(360, 640), 1, longCard(), confirm: false);
    final words = find.textContaining('bright cold day');
    Rect box() => tester.getRect(
      find
          .ancestor(of: words, matching: find.byType(SingleChildScrollView))
          .first,
    );
    final before = box();
    final first = tester.getTopLeft(find.text('Dorian Gray'));
    await tester.tap(find.text('Walden').last);
    await tester.pumpAndSettle();
    expect(find.text('Finish'), findsOneWidget);
    expect(box(), before);
    expect(tester.getTopLeft(find.text('Dorian Gray')), first);
  });

  testWidgets('confirm each answer on: a tap only selects, and another '
      'changes it before Submit', (tester) async {
    final quiz = FakeQuiz(deck: QuizDeck(items: [_choice()]));
    await _open(tester, quiz, QuizMode.daily);
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(quiz.answers, isEmpty);
    expect(find.text('not quite'), findsNothing);
    await tester.tap(find.text('Walden').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(quiz.answers.single.result, 'got');
  });

  testWidgets(
    'the daily round says it is done when the last card is answered',
    (tester) async {
      final quiz = FakeQuiz(
        deck: QuizDeck(items: [_choice()], answeredToday: 2),
      );
      await _open(tester, quiz, QuizMode.daily);
      expect(find.text('3 of 3'), findsOneWidget);
      await tester.tap(find.text('Walden').first);
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('That is today done.'), findsOneWidget);
    },
  );
}
