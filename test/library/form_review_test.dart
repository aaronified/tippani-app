import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/account/prefs_effects.dart';
import 'package:tippani/capture/voice_listener.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/kind_fields.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/voice_screen.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/widgets/field_edge_fade.dart';

import '../support/memory_library.dart';
import '../support/text_ink.dart';

/// The quote and work forms, as the screenshot review asked for them (issue 326).
void main() {
  /// [form] pushed over a page, in the app's own theme and face, on a phone [width] wide.
  Future<void> open(
    WidgetTester tester,
    Widget form, {
    double width = 412,
    double height = 2400,
    double scale = 1,
  }) async {
    await tester.runAsync(() async {
      // the test font draws every letter a full em wide, which no phone does
      final data = ByteData.sublistView(
        File('assets/fonts/Inter.ttf').readAsBytesSync(),
      );
      await (FontLoader(uiFont)..addFont(Future.value(data))).load();
    });
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(ThemeChoice().schemes(null, null).$1),
        home: form,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  String held(WidgetTester tester, String label) =>
      tester.widget<TextField>(field(label)).controller!.text;

  bool saveIsLive(WidgetTester tester) =>
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .onPressed !=
      null;

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  group('a language is shown by its name', () {
    testWidgets('on the work form, and kept as it was stored', (tester) async {
      final lib = MemoryLibrary();
      final work = await lib.addWork(
        const WorkDraft(title: 'Pather Panchali', language: 'bn-IN'),
      );
      await open(tester, WorkFormScreen(store: lib, work: work));
      expect(held(tester, 'Language'), 'Bengali');
      expect(saveIsLive(tester), isFalse);
      await tester.enterText(field('Title'), 'Pather');
      await tester.pump();
      await save(tester);
      expect((await lib.work(work.id))!.language, 'bn-IN');
    });

    testWidgets('one chosen from the suggestions is stored as its code', (
      tester,
    ) async {
      final lib = MemoryLibrary();
      final work = await lib.addWork(
        const WorkDraft(title: 'Candide', language: 'en'),
      );
      await open(tester, WorkFormScreen(store: lib, work: work));
      await tester.enterText(field('Language'), 'Fre');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'French'));
      await tester.pumpAndSettle();
      await save(tester);
      expect((await lib.work(work.id))!.language, 'fr');
    });

    testWidgets('on the quote form too', (tester) async {
      final lib = MemoryLibrary();
      final quote = await lib.addQuote(
        const QuoteDraft(text: 'words', language: 'ar'),
      );
      await open(tester, QuoteFormScreen(store: lib, quote: quote));
      expect(held(tester, 'Language of the words'), 'Arabic');
      await tester.enterText(field('Language of the words'), 'Klingon');
      await tester.pump();
      await save(tester);
      expect((await lib.quote(quote.id))!.language, 'Klingon');
    });
  });

  testWidgets('in Bengali the named language still turns the words its way', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Tr.current = L10n(deviceLanguage: 'bn')..use('bn');
      // the bundled Bengali is read from the assets
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    addTearDown(() => Tr.current = null);
    final lib = MemoryLibrary();
    // letters that read left to right, in a right-to-left language: only the language can say
    final quote = await lib.addQuote(
      const QuoteDraft(text: 'salaam', language: 'ar'),
    );
    await open(tester, QuoteFormScreen(store: lib, quote: quote));
    final words = tester.widget<TextField>(field('salaam'));
    expect(words.textDirection, TextDirection.rtl);
    expect(find.widgetWithText(TextField, 'আরবি'), findsOneWidget);
  });

  testWidgets('the date says what shape it takes, then how it reads', (
    tester,
  ) async {
    final lib = MemoryLibrary();
    final quote = await lib.addQuote(
      const QuoteDraft(
        text: 'words',
        kindFields: KindFields(kind: 'speech'),
      ),
    );
    await open(tester, QuoteFormScreen(store: lib, quote: quote));
    expect(find.text('YYYY, YYYY-MM or YYYY-MM-DD'), findsOneWidget);
    await tester.enterText(field('Date'), '1913-11');
    await tester.pump();
    expect(find.text('November 1913'), findsOneWidget);
    expect(find.text('YYYY, YYYY-MM or YYYY-MM-DD'), findsNothing);
  });

  group('Save on the quote form', () {
    testWidgets('a new quote cannot be saved until it has words', (
      tester,
    ) async {
      await open(tester, QuoteFormScreen(store: MemoryLibrary()));
      expect(saveIsLive(tester), isFalse);
      await tester.enterText(field('Speaker'), 'Thoreau');
      await tester.pump();
      expect(saveIsLive(tester), isFalse);
      await tester.enterText(field('The words'), 'Simplify.');
      await tester.pump();
      expect(saveIsLive(tester), isTrue);
    });

    testWidgets('a quote being changed, only while it differs', (tester) async {
      final lib = MemoryLibrary();
      final quote = await lib.addQuote(
        const QuoteDraft(
          text: 'Simplify.',
          language: 'en',
          tags: ['a', 'b'],
          kindFields: KindFields(
            kind: 'speech',
            occasionDate: '1913',
            occasionCirca: true,
          ),
        ),
      );
      await open(tester, QuoteFormScreen(store: lib, quote: quote));
      expect(saveIsLive(tester), isFalse);
      await tester.enterText(field('The words'), 'Simplify!');
      await tester.pump();
      expect(saveIsLive(tester), isTrue);
      await tester.enterText(field('The words'), 'Simplify. ');
      await tester.pump();
      expect(saveIsLive(tester), isFalse);
      // a choice counts as much as typing does
      await tester.tap(find.byKey(const ValueKey('colour-blue')));
      await tester.pump();
      expect(saveIsLive(tester), isTrue);
      await tester.tap(find.byKey(const ValueKey('colour-yellow')));
      await tester.pump();
      expect(saveIsLive(tester), isFalse);
      await tester.tap(find.text('Favourite'));
      await tester.pump();
      expect(saveIsLive(tester), isTrue);
    });
  });

  group('the kind of a work is one joined control', () {
    final kinds = ['Book', 'Film', 'Show', 'Game', 'Other'];

    for (final (width, scale) in [(360.0, 1.0), (412.0, 1.5)]) {
      testWidgets('all five in sight at ${width.toInt()} wide, '
          '${(scale * 100).round()}% text', (tester) async {
        await open(
          tester,
          WorkFormScreen(store: MemoryLibrary()),
          width: width,
          scale: scale,
        );
        expect(find.byType(SegmentedButton<WorkKind>), findsOneWidget);
        expect(find.byType(ChoiceChip), findsNothing);
        for (final kind in kinds) {
          expect(tester.getRect(find.text(kind)).right, lessThan(width));
        }
        expect(
          brokenWords(tester, find.byType(SegmentedButton<WorkKind>)),
          isEmpty,
        );
      });
    }

    testWidgets('where five cannot fit it scrolls, opening on the chosen one', (
      tester,
    ) async {
      final lib = MemoryLibrary();
      final work = await lib.addWork(
        const WorkDraft(title: 'A', kind: WorkKind.other),
      );
      await open(
        tester,
        WorkFormScreen(store: lib, work: work),
        width: 360,
        scale: 2,
      );
      expect(find.byType(SegmentedButton<WorkKind>), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(
        brokenWords(tester, find.byType(SegmentedButton<WorkKind>)),
        isEmpty,
      );
      final other = tester.getRect(find.text('Other'));
      expect(other.left, greaterThanOrEqualTo(0));
      expect(other.right, lessThanOrEqualTo(360));
      // the other end is a swipe away
      await tester.drag(
        find.byType(SegmentedButton<WorkKind>),
        const Offset(600, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Book'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SegmentedButton<WorkKind>>(
              find.byType(SegmentedButton<WorkKind>),
            )
            .selected,
        {WorkKind.book},
      );
    });
  });

  testWidgets('the colours of a quote have a heading', (tester) async {
    await open(tester, QuoteFormScreen(store: MemoryLibrary()));
    expect(find.text('Colour'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('Colour')).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const ValueKey('colour-yellow'))).dy,
      ),
    );
  });

  testWidgets('a colour name of any length is drawn whole in its chip on a '
      'small phone', (tester) async {
    addTearDown(() => PrefsEffects.apply(ServerPrefs.empty));
    // every length about the one that just fits the row, where the chip used to cut its second line off
    for (var n = 30; n <= 48; n++) {
      final name = 'n${'a ' * ((n - 1) ~/ 2)}${n.isEven ? 'b' : ''}';
      PrefsEffects.apply(ServerPrefs({'catName2': name}));
      await tester.pumpWidget(const SizedBox());
      await open(tester, QuoteFormScreen(store: MemoryLibrary()), width: 360);
      final words = tester.renderObject<RenderParagraph>(find.text(name));
      expect(
        words.size.height,
        greaterThanOrEqualTo(words.getMaxIntrinsicHeight(words.size.width)),
        reason: '"$name" is cut off',
      );
    }
  });

  group('a long box of words fades where it holds more', () {
    final long = List.filled(80, 'It was a bright cold day.').join(' ');

    /// The strip a fade is painted over: the head or the foot of the words, as the fade's own box sees it.
    Rect strip(WidgetTester tester, {required bool foot}) {
      final box = find.byType(FieldEdgeFade).first;
      final words = tester
          .getRect(
            find.descendant(of: box, matching: find.byType(EditableText)),
          )
          .shift(-tester.getTopLeft(box));
      return Rect.fromLTWH(
        words.left,
        foot ? words.bottom - 24 : words.top,
        words.width,
        24,
      );
    }

    Finder fade() => find.byType(WordsFade).first;

    /// Paints a strip just there, among whatever else it paints.
    PaintPattern washes(Rect there) => paints
      ..something((method, args) => method == #drawRect && args[0] == there);

    testWidgets('at the foot first, and at both ends part way down', (
      tester,
    ) async {
      final lib = MemoryLibrary();
      final quote = await lib.addQuote(QuoteDraft(text: long));
      await open(tester, QuoteFormScreen(store: lib, quote: quote));
      expect(fade(), washes(strip(tester, foot: true)));
      expect(fade(), isNot(washes(strip(tester, foot: false))));
      await tester.drag(field('The words'), const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(fade(), washes(strip(tester, foot: false)));
      expect(fade(), washes(strip(tester, foot: true)));
    });

    testWidgets('and not at all where the words fit', (tester) async {
      final lib = MemoryLibrary();
      final quote = await lib.addQuote(const QuoteDraft(text: 'Simplify.'));
      await open(tester, QuoteFormScreen(store: lib, quote: quote));
      expect(fade(), isNot(washes(strip(tester, foot: true))));
      expect(fade(), isNot(washes(strip(tester, foot: false))));
    });
  });

  group('speaking a quote', () {
    testWidgets('offers correcting and using the words once there are some', (
      tester,
    ) async {
      final ear = _Ear();
      await open(tester, VoiceScreen(listener: ear));
      const help = 'Correct anything it got wrong.';
      expect(field('The words'), findsOneWidget);
      expect(find.text(help), findsNothing);
      expect(find.text('Use this text'), findsNothing);
      await tester.tap(find.text('Start speaking'));
      await tester.pump();
      ear.hears!('simplify');
      await tester.pump();
      expect(find.text('Use this text'), findsOneWidget);
      // the next word heard would overwrite a correction
      expect(find.text(help), findsNothing);
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(find.text(help), findsOneWidget);
    });

    testWidgets('says it could not listen as other errors are said', (
      tester,
    ) async {
      await open(tester, VoiceScreen(listener: _Ear()..can = false));
      await tester.tap(find.text('Start speaking'));
      await tester.pumpAndSettle();
      final said = find.textContaining('could not listen');
      final mark = find.byIcon(Ti.alertCircle);
      expect(mark, findsOneWidget);
      expect(tester.getTopRight(mark).dx, lessThan(tester.getTopLeft(said).dx));
    });
  });
}

class _Ear implements VoiceListener {
  bool can = true;
  void Function(String)? hears;

  @override
  Future<bool> start(String locale, void Function(String) words) async {
    hears = words;
    return can;
  }

  @override
  Future<void> stop() async {}
}
