// Home's two typed characters (finding A-18). A reader who has finished the day's cards reads "All caught up" beside
// the app's tick, and the Favourites heading counts beside the app's heart: neither is a character typed into the
// words, which a phone draws in its own font. Setup is a library with favourites and a finished daily quiz.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/quiz/quiz.dart';
import 'package:tippani/screens/dashboard_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/fake_quiz.dart';
import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

void main() {
  testWidgets('a finished day and the favourites count wear the app\'s '
      'glyphs, and no tick or star is typed', (t) async {
    t.view.physicalSize = const Size(800, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lib = MemoryLibrary(clock: () => DateTime(2026, 11, 7, 10));
    final walden = await lib.addWork(const WorkDraft(title: 'Walden'));
    for (var i = 0; i < 2; i++) {
      await lib.addQuote(
        QuoteDraft(text: 'Favourite $i', workId: walden.id, favorite: true),
      );
    }
    SharedPreferences.setMockInitialValues({});
    final controller = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardScreen(
            store: lib,
            quiz: FakeQuiz(
              scoresValue: const QuizScores(
                dailyAnswered: 8,
                dailyGot: 6,
                streak: 4,
                remaining: 0,
                quota: 8,
                practiceAnswered: 0,
                practiceGot: 0,
                states: QuizStates(
                  remembered: 6,
                  forgetting: 2,
                  unseen: 0,
                  total: 8,
                ),
              ),
            ),
            controller: controller,
            picker: _Picker(),
            clock: () => DateTime(2026, 12, 1, 10),
            random: math.Random(1),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    final caught = find.textContaining('All caught up', findRichText: true);
    expect(caught, findsOneWidget);
    expect(
      find.descendant(of: caught, matching: find.byIcon(Ti.circleCheck)),
      findsOneWidget,
    );
    final heading = find.ancestor(
      of: find.text('FAVOURITES'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: heading.first, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: heading.first, matching: find.byIcon(Ti.heartFilled)),
      findsOneWidget,
    );
    expect(find.textContaining('✓', findRichText: true), findsNothing);
    expect(find.textContaining('★', findRichText: true), findsNothing);
  });
}
