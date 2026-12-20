import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/share/share_picture.dart';
import 'package:tippani/share/share_subject.dart';

import '../support/fake_sharer.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

/// The share screen as a reader meets it: the picture first, the options under it (or beside it on a wide screen), and
/// Share, Copy and Save pinned where a scroll cannot take them away.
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

  Future<void> open(WidgetTester tester, Size size, {Quote? the}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          home: ShareScreen(
            subject: QuoteShare(the ?? quote, work),
            picker: _Picker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('on a phone the picture comes before its options', (
    tester,
  ) async {
    await open(tester, const Size(390, 780));
    final picture = tester.getTopLeft(find.byType(SharePicture)).dy;
    final look = tester.getTopLeft(find.text('Look')).dy;
    expect(picture, lessThan(look));
  });

  testWidgets('a short quote leaves no empty screen before the options', (
    tester,
  ) async {
    await open(tester, const Size(390, 900));
    final picture = tester.getBottomLeft(find.byType(SharePicture)).dy;
    final look = tester.getTopLeft(find.text('Look')).dy;
    expect(look - picture, lessThan(120));
  });

  testWidgets('Share, Copy and Save stay put while the options scroll', (
    tester,
  ) async {
    // the test font's letters are wider than the app's, so a phone wide enough for three labelled buttons is wider here
    await open(tester, const Size(440, 640));
    final before = tester.getTopLeft(find.text('Save'));
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Save')), before);
    expect(find.text('Share'), findsWidgets);
    expect(find.text('Copy'), findsOneWidget);
    expect(before.dy, greaterThan(500));
  });

  testWidgets('on a wide screen the picture stands beside the options', (
    tester,
  ) async {
    await open(tester, const Size(1000, 700));
    final picture = tester.getCenter(find.byType(SharePicture));
    final look = tester.getCenter(find.text('Look'));
    expect(picture.dx, lessThan(look.dx));
  });

  testWidgets('the material is chosen from the app’s own list', (tester) async {
    await open(tester, const Size(390, 780));
    expect(
      tester.widget<SharePicture>(find.byType(SharePicture)).material,
      ShareMaterial.manuscript,
    );
    await tester.tap(find.byKey(const ValueKey('share-material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Office'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SharePicture>(find.byType(SharePicture)).material,
      ShareMaterial.office,
    );
  });

  testWidgets('the header names what is shared, and the cross leaves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => openShare(
                  context,
                  QuoteShare(quote, work),
                  picker: _Picker(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Quote · Walden, Thoreau'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Quote · Walden, Thoreau'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('at 150% text the header keeps both its lines whole, inside '
      'the bar', (tester) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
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
    // nothing in the bar ran out of its room, and the second line ends above the format chips under the bar
    expect(tester.takeException(), isNull);
    final sub = tester.getRect(find.text('Quote · Walden, Thoreau'));
    expect(
      sub.bottom,
      lessThanOrEqualTo(tester.getRect(find.text('Picture')).top),
    );
  });

  testWidgets('a very long quote shows the top of its picture, says why '
      'text may suit it better, and unfolds on Show more', (tester) async {
    final long = Quote(
      id: 8,
      workId: 1,
      text: List.filled(
        250,
        'It was a bright cold day in April, and the clocks were striking.',
      ).join(' '),
      translation: '',
      language: '',
      speaker: '',
      chapter: '',
      location: '',
      note: '',
      color: '',
      favorite: false,
      notedAt: DateTime.utc(2026, 11, 6),
      source: 'manual',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      tags: const [],
    );
    await open(tester, const Size(390, 780), the: long);
    expect(find.textContaining('too small to read'), findsOneWidget);
    // the picture's options are a short scroll away, not screens of words away
    final fold = tester.getTopLeft(find.text('Show more')).dy;
    expect(fold, lessThan(780));
    expect(tester.getTopLeft(find.text('Look')).dy, lessThan(fold + 400));
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Look')).dy, greaterThan(fold + 2000));
    // the file is the whole picture, folded or not
    expect(find.textContaining('PNG · 1280 × '), findsOneWidget);
  });

  testWidgets('a short quote is shown whole, with no fold', (tester) async {
    await open(tester, const Size(390, 780));
    expect(find.text('Show more'), findsNothing);
    expect(find.textContaining('too small to read'), findsNothing);
  });

  testWidgets('the caption says how big the file is, in pixels', (
    tester,
  ) async {
    await open(tester, const Size(390, 780));
    expect(find.textContaining('PNG · 1280 × '), findsOneWidget);
  });

  testWidgets('the picture offers look, material and toggles; the parts to '
      'include live on the words formats', (tester) async {
    await open(tester, const Size(390, 780));
    expect(find.text('Include'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Quote colour'), findsOneWidget);
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    expect(find.text('Include'), findsOneWidget);
    expect(find.textContaining('Plain text for X, SMS'), findsOneWidget);
  });

  testWidgets('Save is a labelled button beside Share and Copy', (
    tester,
  ) async {
    await open(tester, const Size(440, 780));
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Copy'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Share'), findsOneWidget);
  });

  testWidgets(
    'on a small phone Share is one whole word, and Copy and Save are their glyphs, named when held',
    (tester) async {
      await open(tester, const Size(360, 640));
      final share = find.descendant(
        of: find.byType(FilledButton),
        matching: find.text('Share'),
      );
      expect(share, findsOneWidget);
      final words = tester.renderObject<RenderParagraph>(share);
      expect(
        words.size.width,
        greaterThanOrEqualTo(words.getMaxIntrinsicWidth(double.infinity)),
        reason: 'Share broken over two lines',
      );
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(find.byTooltip('Copy picture'), findsOneWidget);
    },
  );
}
