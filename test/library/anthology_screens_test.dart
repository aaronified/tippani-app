import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/anthologies/anthologies.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/quote_menu.dart';
import 'package:tippani/screens/anthologies_screen.dart';
import 'package:tippani/screens/anthology_tools.dart';
import 'package:tippani/theme/app_theme.dart';

import '../support/empty_state.dart';
import '../support/fake_anthologies.dart';
import '../support/fake_sharer.dart';
import '../support/memory_library.dart';
import '../support/fake_quiz.dart';

AnthologyEntry entry(
  int id,
  String quote, {
  String credit = '',
  String source = '',
  int workId = 0,
  String character = '',
  String translation = '',
  String quoteNote = '',
  List<String> tags = const [],
  String contextAfter = '',
  Map<String, String> work = const {},
}) => AnthologyEntry(
  kind: 'book',
  itemId: id,
  quote: quote,
  note: '',
  source: source,
  credit: credit,
  color: 'blue',
  language: '',
  locator: '',
  workId: workId,
  characterName: character,
  translation: translation,
  quoteNote: quoteNote,
  tags: tags,
  contextAfter: contextAfter,
  work: work,
);

class _Picker implements BackupPicker {
  final saved = <String>[];

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved.add(fileName);
    return true;
  }

  @override
  Future<PickedFile?> pick() async => null;
}

void main() {
  late FakeAnthologies service;
  late _Picker picker;
  late FakeSharer sharer;
  late Anthology a;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    sharer = FakeSharer();
    await tester.pumpWidget(
      sharer.around(
        MaterialApp(
          home: AnthologyScreen(service: service, id: a.id, picker: picker),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  setUp(() {
    service = FakeAnthologies();
    picker = _Picker();
    a = service.seed('Openings');
    service.put(a.id, entry(1, 'First one.', credit: 'Ann'));
    service.put(a.id, entry(2, 'Second one.', credit: 'Bob'));
  });

  testWidgets('a heading is added at the end, edited, moved and deleted', (
    tester,
  ) async {
    await open(tester);
    await choose(tester, 'Add a heading');
    await tester.enterText(
      find.widgetWithText(TextField, 'Heading'),
      'Part one',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Part one'), findsOneWidget);
    expect(service.order(a.id), ['book/1', 'book/2', 'section/1']);

    // move it up past the second passage with its menu
    await tester.tap(find.byTooltip('More for this one').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move up'));
    await tester.pumpAndSettle();
    expect(service.order(a.id), ['book/1', 'section/1', 'book/2']);

    await tester.tap(find.byTooltip('More for this one').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit heading'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Heading'), 'Part 1');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Part 1'), findsOneWidget);

    await tester.tap(find.byTooltip('More for this one').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete heading'));
    await tester.pumpAndSettle();
    expect(find.text('Part 1'), findsNothing);
    expect(service.order(a.id), ['book/1', 'book/2']);
  });

  testWidgets(
    'a passage moves down with its menu, and the order is the server\'s',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('More for this one').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      expect(service.order(a.id), ['book/2', 'book/1']);
      expect(
        tester.getTopLeft(find.text('“Second one.”')).dy,
        lessThan(tester.getTopLeft(find.text('“First one.”')).dy),
      );
    },
  );

  testWidgets('a passage can be dragged into place', (tester) async {
    await open(tester);
    final handle = find.text('“First one.”');
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 400));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      service.calls.any((c) => c.startsWith('move ${a.id} book/1')),
      isTrue,
    );
    expect(service.order(a.id), ['book/2', 'book/1']);
  });

  testWidgets('commentary is written for a passage and shown above it', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('More for this one').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commentary'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Read this first.');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(service.calls.last, 'note ${a.id} book/1 Read this first.');
    expect(find.text('Read this first.'), findsOneWidget);
  });

  testWidgets('what it shows can be switched, and the page follows', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('— Ann'), findsOneWidget);
    await choose(tester, 'What it shows…');
    await tester.tap(find.widgetWithText(SwitchListTile, 'Who it is by'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(service.rowOf(a.id)['hide_credit'], true);
    expect(find.text('— Ann'), findsNothing);
  });

  testWidgets('grouping puts a heading over each run of the same book', (
    tester,
  ) async {
    service.put(a.id, entry(3, 'Third.', source: 'Walden', workId: 4));
    service.put(a.id, entry(4, 'Fourth.', source: 'Walden', workId: 4));
    await open(tester);
    expect(find.text('Walden'), findsNothing);
    await choose(tester, 'Group by…');
    await tester.tap(find.text('Book or film'));
    await tester.pumpAndSettle();
    expect(service.calls.last, 'group ${a.id} work');
    // one heading, over the two passages from the same book, though both show the book
    expect(find.text('Walden'), findsOneWidget);
  });

  testWidgets('a fill previews, then adds what the search found', (
    tester,
  ) async {
    service.fills['scope=all&favourite=yes'] = [
      entry(10, 'Loved one.'),
      entry(11, 'Loved two.'),
    ];
    await open(tester);
    await choose(tester, 'Fill from…');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Fill now'))
          .onPressed,
      isNotNull,
      reason: '"everything" needs nothing more chosen',
    );
    await tester.tap(find.text('My favourites'));
    await tester.pump();
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 passages match'), findsOneWidget);
    expect(service.order(a.id), [
      'book/1',
      'book/2',
    ], reason: 'a preview adds nothing');

    await tester.tap(find.text('Fill now'));
    await tester.pumpAndSettle();
    expect(service.order(a.id), ['book/1', 'book/2', 'book/10', 'book/11']);
    expect(find.text('Added 2 passages.'), findsOneWidget);
  });

  testWidgets('a source that needs a choice stays blocked until it is made', (
    tester,
  ) async {
    await open(tester);
    await choose(tester, 'Fill from…');
    await tester.tap(find.text('A tag'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Fill now'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a passage taken out can be put back from the list of those', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('More for this one').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from anthology'));
    await tester.pumpAndSettle();
    expect(find.text('“First one.”'), findsNothing);
    await choose(tester, 'Taken out…');
    expect(find.text('“First one.”'), findsOneWidget);
    await tester.tap(find.text('Put back'));
    await tester.pumpAndSettle();
    expectEmptyState(tester, 'Nothing was taken out of this anthology.');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('“First one.”'), findsOneWidget);
  });

  testWidgets('Share offers the text, the Markdown file and the EPUB book', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();
    for (final f in ['Plain text', 'Markdown', 'EPUB book']) {
      expect(find.text(f), findsOneWidget, reason: f);
    }
    // the Markdown is the server's file, read into the box and saved by name
    await tester.tap(find.text('Markdown'));
    await tester.pumpAndSettle();
    expect(service.calls, contains('export ${a.id} md'));
    expect(find.text('# Openings\n'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(picker.saved, ['tippani-Openings.md']);
    expect(find.text('Saved.'), findsOneWidget);

    // the EPUB is a file: it can be sent or saved, not copied
    await tester.tap(find.text('EPUB book'));
    await tester.pumpAndSettle();
    expect(find.text('Openings.epub'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();
    expect(sharer.files.map((f) => f.name), ['Openings.epub']);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(picker.saved.last, 'Openings.epub');
  });

  testWidgets('a server that cannot make the file says so and the text stays', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();
    service.fail = const AnthologyException('The server is not answering.');
    await tester.tap(find.text('EPUB book'));
    await tester.pumpAndSettle();
    expect(find.text('The server is not answering.'), findsOneWidget);
    expect(sharer.files, isEmpty);
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();
    expect(sharer.texts.single, startsWith('Openings'));
  });

  testWidgets('a quote in a list offers Add to anthology only where it can', (
    tester,
  ) async {
    final q = Quote(
      id: 1,
      serverId: 5,
      workId: null,
      text: 'Simplify.',
      translation: '',
      language: '',
      speaker: '',
      chapter: '',
      location: '',
      note: '',
      color: 'blue',
      favorite: false,
      notedAt: DateTime.utc(2026),
      source: 'manual',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      tags: const [],
    );
    Widget tile({required bool available}) {
      final lib = MemoryLibrary();
      return MaterialApp(
        home: Scaffold(
          body: QuoteTile(
            quote: q,
            work: null,
            onTap: () {},
            onFavourite: () {},
            menu: QuoteMenu(
              store: lib,
              quote: q,
              picker: picker,
              anthologies: FakeAnthologies(available: available),
              onChanged: () {},
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(tile(available: false));
    await tester.tap(find.byTooltip('More for this quote'));
    await tester.pumpAndSettle();
    expect(find.text('Add to anthology'), findsNothing);
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(tile(available: true));
    await tester.tap(find.byTooltip('More for this quote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to anthology'));
    await tester.pumpAndSettle();
    expect(find.text('A new anthology…'), findsOneWidget);
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Simplify.'));
    await tester.pumpAndSettle();
    expect(
      find.text('A new anthology…'),
      findsOneWidget,
      reason: 'the menu and a long press both open the chooser',
    );
  });

  testWidgets('Practise runs the quiz on this anthology only', (tester) async {
    final quiz = FakeQuiz();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AnthologyScreen(service: service, id: a.id, quiz: quiz),
      ),
    );
    await tester.pumpAndSettle();
    await choose(tester, 'Practise');
    await tester.pump();
    expect(quiz.practiceAnthologies, [a.id]);
  });

  testWidgets(
    'there is no Practise without the quiz, or with nothing to practise',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Practise'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      final empty = service.seed('Empty');
      await tester.pumpWidget(
        MaterialApp(
          home: AnthologyScreen(
            key: const ValueKey('another'),
            service: service,
            id: empty.id,
            quiz: FakeQuiz(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Practise'), findsNothing);
    },
  );

  testWidgets('the epigraph and dedication are kept', (tester) async {
    await open(tester);
    await choose(tester, 'Cover and front…');
    await tester.enterText(
      find.widgetWithText(TextField, 'Epigraph'),
      'Begin.',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Dedication'),
      'For you',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(service.rowOf(a.id)['epigraph'], 'Begin.');
    expect(find.text('Begin.'), findsOneWidget);
    expect(find.text('For you'), findsOneWidget);
  });

  testWidgets('a description written by hand shows on the book\'s page', (
    tester,
  ) async {
    await open(tester);
    await choose(tester, 'Cover and front…');
    await tester.enterText(
      find.widgetWithText(TextField, 'Description'),
      'Sayings gathered over a decade.',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      service.rowOf(a.id)['description'],
      'Sayings gathered over a decade.',
    );
    expect(find.text('Sayings gathered over a decade.'), findsOneWidget);
    // with no poster there is no block repeating the name the bar already says
    expect(find.byType(AnthologyPoster), findsNothing);
  });

  testWidgets(
    'Cover and front offers a poster, and a removal only once there is one',
    (tester) async {
      await open(tester);
      await choose(tester, 'Cover and front…');
      expect(find.text('Add a poster'), findsOneWidget);
      expect(find.text('Remove poster'), findsNothing);
    },
  );

  testWidgets(
    'a server without posters is not offered them, nor a description',
    (tester) async {
      service.hasPoster = false;
      await open(tester);
      await choose(tester, 'Cover and front…');
      expect(find.text('Add a poster'), findsNothing);
      expect(find.widgetWithText(TextField, 'Description'), findsNothing);
      expect(find.widgetWithText(TextField, 'Epigraph'), findsOneWidget);
    },
  );

  testWidgets(
    'the bar leaves the title its room: Edit and Delete are in the menu, not two more icons',
    (tester) async {
      await open(tester);
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
      await choose(tester, 'Edit');
      expect(find.text('Edit anthology'), findsOneWidget);
    },
  );

  testWidgets('a passage has one menu, and removing it is in that menu', (
    tester,
  ) async {
    await open(tester);
    // no loose cross beside the menu: the old one sat a slip away from it
    expect(find.byTooltip('Remove from anthology'), findsNothing);
    await tester.tap(find.byTooltip('More for this one').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from anthology'));
    await tester.pumpAndSettle();
    expect(find.text('“First one.”'), findsNothing);
    expect(find.text('“Second one.”'), findsOneWidget);
  });

  test('a text field is a well: its fill is not the colour of the dialog it sits in', () {
    for (final b in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFFB4482D),
        brightness: b,
      );
      final theme = buildTheme(scheme);
      expect(
        theme.inputDecorationTheme.fillColor,
        isNot(scheme.surfaceContainerHigh),
        reason:
            'a dialog is surfaceContainerHigh; a field of that colour vanishes into it ($b)',
      );
      final border =
          theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
      expect(border.borderSide, isNot(BorderSide.none));
    }
  });

  // the sheet is a long list; the part wanted is built only once it is scrolled to
  Finder sheetScroll() => find
      .descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      )
      .first;

  testWidgets(
    'a server that cannot keep a passage\'s own parts is not offered them',
    (tester) async {
      service.hasEntryDisplay = false;
      await open(tester);
      await tester.tap(find.byTooltip('More for this one').first);
      await tester.pumpAndSettle();
      expect(find.text('What it shows and says'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await choose(tester, 'What it shows…');
      // the switches of an older server are all still there, and the new ones are not
      expect(find.byKey(const ValueKey('switch-hide_credit')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('switch-publisher')),
        300,
        scrollable: sheetScroll(),
      );
      expect(find.byKey(const ValueKey('switch-translation')), findsNothing);
    },
  );

  group('what a passage shows and says (the quote\'s own parts)', () {
    setUp(() {
      service = FakeAnthologies();
      a = service.seed('Poems');
      service.put(
        a.id,
        entry(
          1,
          'Where the mind is without fear',
          translation: 'A mind with no fear in it.',
          quoteNote: 'My father\'s favourite.',
          tags: ['hope', 'poems'],
          contextAfter: 'And the head is held high.',
        ),
      );
    });

    testWidgets(
      'the quote\'s note shows as it always did, the rest wait to be asked for',
      (tester) async {
        await open(tester);
        expect(find.text('My father\'s favourite.'), findsOneWidget);
        for (final hidden in [
          'A mind with no fear in it.',
          'hope · poems',
          'And the head is held high.',
        ]) {
          expect(find.text(hidden), findsNothing, reason: hidden);
        }
      },
    );

    testWidgets(
      'switching them on in What it shows draws them, and saves them as the server stores them',
      (tester) async {
        await open(tester);
        await choose(tester, 'What it shows…');
        for (final k in ['translation', 'tags', 'context']) {
          await tester.ensureVisible(find.byKey(ValueKey('switch-$k')));
          await tester.tap(find.byKey(ValueKey('switch-$k')));
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          service.calls.last,
          allOf(
            contains('translation: true'),
            contains('tags: true'),
            contains('context: true'),
          ),
        );
        expect(find.text('A mind with no fear in it.'), findsOneWidget);
        expect(find.text('hope · poems'), findsOneWidget);
        expect(find.text('And the head is held high.'), findsOneWidget);
      },
    );

    testWidgets(
      'what the book knows is drawn only for the switches that are on, with its name',
      (tester) async {
        service.put(
          a.id,
          entry(2, 'Second.', work: {'year': '1913', 'publisher': 'Parnassus'}),
        );
        await open(tester);
        expect(find.textContaining('1913'), findsNothing);
        await choose(tester, 'What it shows…');
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('switch-year')),
          300,
          scrollable: sheetScroll(),
        );
        await tester.tap(find.byKey(const ValueKey('switch-year')));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Year: 1913'), findsOneWidget);
        expect(find.textContaining('Parnassus'), findsNothing);
      },
    );

    testWidgets('a passage is offered only the switches that can apply to it', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byTooltip('More for this one').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('What it shows and says'));
      await tester.pumpAndSettle();
      // a standalone-style book passage has a translator and no director or ISBN-less film field
      expect(find.byKey(const ValueKey('display-translation')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('display-translator')),
        300,
        scrollable: sheetScroll(),
      );
      expect(find.byKey(const ValueKey('display-director')), findsNothing);
      expect(find.byKey(const ValueKey('display-media_type')), findsNothing);
    });

    testWidgets('one passage can hide what its anthology shows', (
      tester,
    ) async {
      await open(tester);
      await choose(tester, 'What it shows…');
      await tester.ensureVisible(
        find.byKey(const ValueKey('switch-translation')),
      );
      await tester.tap(find.byKey(const ValueKey('switch-translation')));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('A mind with no fear in it.'), findsOneWidget);

      await tester.tap(find.byTooltip('More for this one').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('What it shows and says'));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('display-translation'));
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(service.calls.last, contains('translation: false'));
      expect(find.text('A mind with no fear in it.'), findsNothing);
    });

    testWidgets(
      'a passage can say its translation differently, and put the quote\'s own back',
      (tester) async {
        await open(tester);
        await tester.tap(find.byTooltip('More for this one').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('What it shows and says'));
        await tester.pumpAndSettle();
        final box = find.byKey(const ValueKey('say-translation'));
        await tester.scrollUntilVisible(box, 300, scrollable: sheetScroll());
        await tester.enterText(box, 'A fearless mind.');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(service.calls.last, contains('translation: A fearless mind.'));
        // the entry now says it, and the library's words are kept for putting back
        final e = (await service.get(a.id)).entries.single;
        expect(e.translation, 'A fearless mind.');
        expect(e.originals['translation'], 'A mind with no fear in it.');

        await tester.tap(find.byTooltip('More for this one').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('What it shows and says'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('put-back-translation')),
          300,
          scrollable: sheetScroll(),
        );
        await tester.tap(find.byKey(const ValueKey('put-back-translation')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          (await service.get(a.id)).entries.single.translation,
          'A mind with no fear in it.',
        );
        // put back is "forget the restatement", not "restate it as the quote's own words": the second would go
        // on saying the old words after the library's change
        expect(service.calls.last, contains('translation: null'));
        expect((await service.get(a.id)).entries.single.edits, isEmpty);
      },
    );
  });
}
