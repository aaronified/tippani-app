import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/quiz/quiz.dart';
import 'package:tippani/screens/admin_widgets.dart';
import 'package:tippani/screens/prefs_widgets.dart';
import 'package:tippani/screens/quiz_screen.dart';

import '../support/fake_preferences.dart';
import '../support/fake_quiz.dart';

// BENGALI HAS NO CAPITALS. A reader with the app in Bengali opens the quiz and a settings page, and reads a question
// with no English noun in it and headings that are not small print. This knows the words on the screen and how large
// they are drawn; the quiz's one card is what a server would send.

Future<L10n> _bengali(WidgetTester t) async {
  final bn = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: 'bn')..use('bn');
    await l.loaded;
    return l;
  }))!;
  Tr.current = bn;
  addTearDown(() => Tr.current = null);
  return bn;
}

double _size(WidgetTester t, Finder words) => t
    .widget<RichText>(
      find.descendant(of: words, matching: find.byType(RichText)),
    )
    .text
    .style!
    .fontSize!;

void main() {
  testWidgets('the quiz asks which বই, with no English noun and no capitals '
      'forced on it', (t) async {
    final bn = await _bengali(t);
    await t.pumpWidget(
      L10nScope(
        l10n: bn,
        child: MaterialApp(
          builder: (context, child) => PrefsScope(
            source: FakePreferences({'srSubmit': true}),
            child: child!,
          ),
          home: QuizScreen(
            service: FakeQuiz(
              deck: QuizDeck(
                items: [
                  const QuizCard(
                    kind: 'book',
                    id: 7,
                    direction: 'source',
                    quote: 'Simplify, simplify.',
                    title: 'Walden',
                    options: ['Walden', 'Emma'],
                    answer: 0,
                  ),
                ],
                quota: 8,
              ),
            ),
            mode: QuizMode.daily,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('এই উদ্ধৃতিটা কোন বই থেকে?'), findsOneWidget);
    expect(find.textContaining('BOOK'), findsNothing);
    expect(find.textContaining('book'), findsNothing);
  });

  testWidgets('a Bengali heading is larger than the small capitals of an '
      'English one, and a Latin name in it is left as written', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AdminHeading('Keys and credentials')),
      ),
    );
    final english = _size(t, find.text('KEYS AND CREDENTIALS'));

    final bn = await _bengali(t);
    await t.pumpWidget(
      L10nScope(
        l10n: bn,
        child: const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AdminHeading('KOReader সেটআপ'),
                PrefGroup(title: 'সংযোগ', children: [SizedBox(height: 10)]),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('KOREADER সেটআপ'), findsNothing);
    expect(_size(t, find.text('KOReader সেটআপ')), greaterThan(english));
    expect(_size(t, find.text('সংযোগ')), greaterThan(english));
  });
}
