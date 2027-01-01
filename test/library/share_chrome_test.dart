import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/share/share_picture.dart';
import 'package:tippani/share/share_subject.dart';
import 'package:tippani/theme/app_theme.dart';

import '../support/fake_sharer.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

/// The share screen wears the app's own chips, bar and switch.
void main() {
  final quote = Quote(
    id: 7,
    workId: 1,
    text: 'Simplify, simplify.',
    translation: '',
    language: '',
    speaker: '',
    chapter: 'Economy',
    location: 'p. 8',
    note: '',
    color: 'blue',
    favorite: false,
    notedAt: DateTime.utc(2026, 11, 6),
    source: 'manual',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    tags: const [],
  );
  final work = Work(
    id: 1,
    kind: WorkKind.book,
    title: 'Walden',
    creator: 'Thoreau',
    year: 1854,
    language: '',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  Future<void> open(WidgetTester tester, {double text = 1}) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          theme: buildTheme(const ColorScheme.light()),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: ShareScreen(
            subject: QuoteShare(quote, work),
            picker: _Picker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The outline a chip is drawn with.
  ShapeBorder shapeOf(WidgetTester tester, Finder chip) =>
      (tester
                  .widget<Ink>(
                    find.descendant(of: chip, matching: find.byType(Ink)).first,
                  )
                  .decoration!
              as ShapeDecoration)
          .shape;

  testWidgets('the format and include chips are the app’s pills, the chosen '
      'one outlined like the rest', (tester) async {
    await open(tester);
    void pills(Finder chips) {
      expect(chips, findsWidgets);
      for (var i = 0; i < chips.evaluate().length; i++) {
        final shape = shapeOf(tester, chips.at(i));
        expect(shape, isA<StadiumBorder>());
        final side = (shape as StadiumBorder).side;
        expect(side.style, BorderStyle.solid);
        expect(side.color.a, greaterThan(0));
      }
    }

    pills(find.byType(ChoiceChip));
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    pills(find.byType(FilterChip));
  });

  testWidgets('the format row leaves its chips room for their shadow', (
    tester,
  ) async {
    await open(tester);
    final chip = find.widgetWithText(ChoiceChip, 'Picture');
    final row = tester.getRect(
      find.ancestor(of: chip, matching: find.byType(SingleChildScrollView)),
    );
    final pill = tester.getRect(
      find.descendant(of: chip, matching: find.byType(Ink)).first,
    );
    expect(pill.left - row.left, greaterThanOrEqualTo(12));
    expect(row.bottom - pill.bottom, greaterThanOrEqualTo(4));
  });

  testWidgets('Share, Copy and Save float in one of the app’s bars', (
    tester,
  ) async {
    await open(tester);
    final bar = find.byKey(const ValueKey('share-actions'));
    final rect = tester.getRect(bar);
    expect(rect.left, greaterThan(0));
    expect(rect.right, lessThan(412));
    expect(rect.bottom, lessThan(860));
    final share = find.descendant(of: bar, matching: find.text('Share'));
    expect(share, findsOneWidget);
    // no line is ruled across the page above it
    final ruled = tester
        .widgetList<DecoratedBox>(
          find.ancestor(of: bar, matching: find.byType(DecoratedBox)),
        )
        .where(
          (b) =>
              b.decoration is BoxDecoration &&
              (b.decoration as BoxDecoration).border != null,
        );
    expect(ruled, isEmpty);
  });

  testWidgets('Quote colour is a switch that says what it does and whether it '
      'is on', (tester) async {
    await open(tester);
    final toggle = find.widgetWithText(SwitchListTile, 'Quote colour');
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(
      find.text(
        "Adds the quote's colour to the picture, as a stripe beside the words.",
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(tester.widget<SharePicture>(find.byType(SharePicture)).tint, isTrue);
  });

  for (final (text, air) in [(1.0, 5.0), (1.5, 2.5)]) {
    testWidgets('at ${(text * 100).round()}% text the title’s second line '
        'stands clear of the bar’s edge', (tester) async {
      await open(tester, text: text);
      final bar = tester.getRect(find.byKey(const ValueKey('top-bar-unit')));
      final sub = tester.getRect(find.text('Quote · Walden, Thoreau'));
      expect(bar.bottom - sub.bottom, greaterThanOrEqualTo(air));
      final head = tester.getRect(find.text('Share').first);
      expect(head.top - bar.top, greaterThanOrEqualTo(air));
    });
  }
}
