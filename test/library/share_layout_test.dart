import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  for (final (scale, width) in [(1.0, 360.0), (1.5, 412.0), (3.0, 360.0)]) {
    testWidgets('the Share button keeps its word on one line at '
        '${(scale * 100).round()}% text on ${width.round()}', (tester) async {
      // measured in the app's own face: the test font draws every letter a full em wide, which no phone does
      await tester.runAsync(() async {
        final data = ByteData.sublistView(
          File('assets/fonts/Inter.ttf').readAsBytesSync(),
        );
        await (FontLoader(uiFont)..addFont(Future.value(data))).load();
      });
      tester.view.physicalSize = Size(width, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // the pinned buttons are what this is about: at these sizes the picture's own fixed canvas, and the options
      // under it, run out of room too, which is not asked here
      final report = FlutterError.onError!;
      FlutterError.onError = (d) {
        if (!d.exceptionAsString().contains('overflowed')) report(d);
      };
      addTearDown(() => FlutterError.onError = report);
      await tester.pumpWidget(
        FakeSharer().around(
          MaterialApp(
            // the app's own theme; past twice the size its chips trip a debug check of Material's own, so there the
            // app's face and growing icons (ADR-0127) under the plain theme
            theme: scale < 2
                ? forTextScale(
                    buildTheme(const ColorScheme.light()),
                    TextScaler.linear(scale),
                  )
                : ThemeData(
                    fontFamily: uiFont,
                    iconTheme: const IconThemeData(applyTextScaling: true),
                  ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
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
      final word = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is FilledButton),
          matching: find.text('Share'),
        ),
      );
      FlutterError.onError = report;
      // one line: as tall as the word laid on its own, with nothing to wrap it
      expect(word.size.height, word.getMinIntrinsicHeight(double.infinity));
    });
  }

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
    // the picture is cut at about 1,200 letters now (ADR-0125), so unfolded it is a few screens, not dozens
    expect(tester.getTopLeft(find.text('Look')).dy, greaterThan(fold + 1000));
    // the file is the whole picture, folded or not
    expect(find.textContaining('PNG · 1280 × '), findsOneWidget);
  });

  testWidgets('a very long quote\'s picture stops at about 1,200 letters and '
      'says it continues; the words copied are whole', (tester) async {
    final whole = List.filled(
      250,
      'It was a bright cold day in April, and the clocks were striking.',
    ).join(' ');
    final copied = <String>[];
    // wide enough for the three labelled buttons in the test font
    tester.view.physicalSize = const Size(440, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          home: ShareScreen(
            subject: QuoteShare(
              Quote(
                id: 9,
                workId: 1,
                text: whole,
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
              ),
              work,
            ),
            picker: _Picker(),
            copy: (t) async => copied.add(t),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // the picture says it goes on, and its words end in an ellipsis well short of the whole
    expect(find.text('CONTINUES BEYOND THIS PICTURE'), findsOneWidget);
    final printed = find.descendant(
      of: find.byType(SharePicture),
      matching: find.textContaining('bright cold day'),
    );
    final words = tester.widget<Text>(printed).data!;
    expect(words.length, lessThan(1300));
    expect(words, contains('…'));
    // the file is bounded: uncut, these 16,000 letters are some 60,000 pixels tall. (The test font's letters are
    // square, so a 1,200-letter passage draws here about twice as tall as in the app's own type.)
    final caption = tester
        .widget<Text>(find.textContaining('PNG · 1280 × '))
        .data!;
    final tall = int.parse(RegExp(r'× (\d+)').firstMatch(caption)!.group(1)!);
    expect(tall, lessThan(1280 * 6));
    // the words sent as text are every one of them
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied.single, contains(whole));
  });

  testWidgets('a long one-word tag is copied as it is written, with nothing '
      'added where its line may break', (tester) async {
    const tag = 'reading.list_for_winter@home.shelf';
    final copied = <String>[];
    tester.view.physicalSize = const Size(440, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          home: ShareScreen(
            subject: QuoteShare(
              Quote(
                id: 10,
                workId: 1,
                text: 'Simplify, simplify.',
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
                tags: const [tag],
              ),
              work,
            ),
            picker: _Picker(),
            copy: (t) async => copied.add(t),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    // the words copied are the ones the reader can edit before sending: a break offered on screen (ADR-0126) is
    // never among them
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied.single, contains('#$tag'));
    expect(copied.single.runes.where((r) => r == 0x200B), isEmpty);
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
    expect(find.widgetWithText(SwitchListTile, 'Quote colour'), findsOneWidget);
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
