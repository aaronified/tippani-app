import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/problem_note.dart';

import '../support/work_page_rig.dart' show WorkPageRig;
import '../support/fake_sharer.dart';
import '../support/memory_library.dart';
import '../support/tick.dart';

/// A library whose search for `alpha` does not answer until [gate] is completed (and for `beta` until [betaGate]
/// is), so a test can make an old search finish after a newer one was asked for.
class SlowLibrary extends MemoryLibrary {
  final gate = Completer<void>();
  Completer<void> betaGate = Completer<void>()..complete();

  @override
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
    int? limit,
    int offset = 0,
  }) async {
    if (query == 'alpha') await gate.future;
    if (query == 'beta') await betaGate.future;
    return super.quotes(
      workId: workId,
      query: query,
      favouritesOnly: favouritesOnly,
      tag: tag,
      boardId: boardId,
      unfiled: unfiled,
      standalone: standalone,
      onThisDay: onThisDay,
      limit: limit,
      offset: offset,
    );
  }
}

class FakePicker implements BackupPicker {
  final saved = <String, String>{};

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved[fileName] = utf8.decode(bytes);
    return true;
  }

  @override
  Future<PickedFile?> pick() async => null;
}

late MemoryLibrary lib;
late FakePicker picker;
late FakeSharer sharer;

/// Opens the library screen. [seed] fills the library first: the screen reads it once when it opens, so a
/// test that wants quotes already there must put them there before this.
Future<void> open(
  WidgetTester tester, {
  Future<void> Function(MemoryLibrary lib)? seed,
}) async {
  // Tall, so the whole of a form is built: a ListView builds only what is on screen.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  lib = MemoryLibrary();
  picker = FakePicker();
  sharer = FakeSharer();
  if (seed != null) await seed(lib);
  await tester.pumpWidget(
    sharer.around(
      MaterialApp(
        home: LibraryScreen(store: lib, picker: picker),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// Presses a page's add button, which is a glyph whose words are its tooltip.
Future<void> tapAdd(WidgetTester tester, String words) async {
  await tester.tap(find.byTooltip(words));
  await tester.pumpAndSettle();
}

/// Presses a form's tick, which is a glyph whose words are its tooltip.
Future<void> tapTick(WidgetTester tester, String words) async {
  await tester.tap(find.byTooltip(words));
  await tester.pumpAndSettle();
}

Future<void> addQuote(
  WidgetTester tester,
  String words, {
  String? speaker,
  String? tags,
}) async {
  await tapAdd(tester, 'Add a quote');
  await tester.enterText(field('The words'), words);
  if (speaker != null) await tester.enterText(field('Speaker'), speaker);
  if (tags != null) await tester.enterText(field('Tags'), tags);
  // Save lights on the frame after the typing
  await tester.pump();
  await tapTick(tester, 'Save');
}

void main() {
  group('the library tab', () {
    testWidgets(
      'the app opens on the library, and the server is the first thing in Settings',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final store = SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        );
        final c = AppController(store);
        await tester.pumpWidget(
          TippaniApp(
            controller: c,
            harness: Harness.fake(
              store,
              controller: c,
              library: MemoryLibrary(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // the app opens on the Library: the books
        expect(find.text('No books yet.'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);
        await tapText(tester, 'Settings');
        expect(find.text('Connect to your server'), findsOneWidget);
      },
    );

    testWidgets('an empty library says so', (tester) async {
      await open(tester);
      expect(find.textContaining('No quotes yet'), findsOneWidget);
      expect(find.text('Quotes 0'), findsOneWidget);
    });
  });

  group('the Quotes section', () {
    testWidgets('is the quote board: only quotes with no work behind them', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = MemoryLibrary();
      final book = await store.addWork(
        const WorkDraft(title: 'Walden', creator: 'Thoreau'),
      );
      await store.addQuote(QuoteDraft(text: 'From a book', workId: book.id));
      await store.addQuote(const QuoteDraft(text: 'A proverb on the board'));
      await tester.pumpWidget(
        MaterialApp(
          home: LibraryScreen(
            store: store,
            picker: FakePicker(),
            section: LibrarySection.quotes,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A proverb on the board'), findsOneWidget);
      expect(find.text('From a book'), findsNothing);
    });
  });

  group('quotes', () {
    testWidgets('a quote is added, listed with who said it, and counted', (
      tester,
    ) async {
      await open(tester);
      await addQuote(
        tester,
        'I went to the woods',
        speaker: 'Thoreau',
        tags: 'nature, life',
      );
      expect(find.text('I went to the woods'), findsOneWidget);
      expect(find.text('Thoreau'), findsOneWidget);
      expect(find.text('#life'), findsOneWidget);
      expect(find.text('#nature'), findsOneWidget);
      expect(find.text('Quotes 1'), findsOneWidget);
      expect((await lib.quotes()).single.tags, ['life', 'nature']);
    });

    testWidgets('a quote with no words cannot be saved', (tester) async {
      await open(tester);
      await addQuote(tester, '   ');
      // still on the form, with Save off
      expect(tickLit(tester, find.byTooltip('Save')), isFalse);
      expect(await lib.quotes(), isEmpty);
    });

    testWidgets('a quote can be given to a work made on the spot', (
      tester,
    ) async {
      await open(tester);
      await tapAdd(tester, 'Add a quote');
      await tester.enterText(field('The words'), 'Call me Ishmael.');
      await tapText(tester, 'New work');
      await tester.enterText(field('Title'), 'Moby-Dick');
      await tester.enterText(field('Author'), 'Herman Melville');
      await tapTick(tester, 'Save');
      await tapTick(tester, 'Save');
      final q = (await lib.quotes()).single;
      expect((await lib.work(q.workId!))!.title, 'Moby-Dick');
      expect(find.text('Moby-Dick'), findsOneWidget);
    });

    testWidgets(
      'search narrows the list, says when nothing matches, and clears',
      (tester) async {
        await open(tester);
        await addQuote(tester, 'alpha words');
        await addQuote(tester, 'beta words');
        await tester.enterText(find.byType(TextField).first, 'alpha');
        await tester.pump(
          const Duration(milliseconds: 300),
        ); // the box searches once the reader pauses
        await tester.pumpAndSettle();
        expect(find.text('alpha words'), findsOneWidget);
        expect(find.text('beta words'), findsNothing);
        await tester.enterText(find.byType(TextField).first, 'gamma');
        await tester.pump(
          const Duration(milliseconds: 300),
        ); // the box searches once the reader pauses
        await tester.pumpAndSettle();
        expect(find.text('Nothing matches “gamma”.'), findsOneWidget);
        await tester.tap(find.byTooltip('Clear'));
        await tester.pumpAndSettle();
        expect(find.text('alpha words'), findsOneWidget);
        expect(find.text('beta words'), findsOneWidget);
      },
    );

    testWidgets(
      'a quote found by its note says so under the card, and the words are marked',
      (tester) async {
        await open(
          tester,
          seed: (lib) async {
            await lib.addQuote(const QuoteDraft(text: 'Trojans fell.'));
            await lib.addQuote(
              const QuoteDraft(
                text: 'We are what we repeatedly do.',
                note: 'a troublesome misattribution',
              ),
            );
          },
        );
        await tester.enterText(find.byType(TextField).first, 'tro');
        await tester.pump(
          const Duration(milliseconds: 300),
        ); // the box searches once the reader pauses
        await tester.pumpAndSettle();
        // the first matched in its words, which the card shows: no line of its own
        expect(
          find.textContaining('Trojans fell.', findRichText: true),
          findsOneWidget,
        );
        // the second matched in a note it does not show: one line, the field and the piece around the match
        expect(
          find.textContaining(
            'Note a troublesome misattribution',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Note ', findRichText: true),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a work found by its series says so under the tile; one found by its title does not',
      (tester) async {
        await open(
          tester,
          seed: (lib) async {
            final a = await lib.addWork(
              const WorkDraft(title: 'Sapiens', creator: 'Yuval Noah Harari'),
            );
            await lib.setWorkDetails(
              a.id,
              const WorkDetails(series: 'Trojan Cycle'),
            );
            await lib.addWork(
              const WorkDraft(title: 'Troy', creator: 'Stephen Fry'),
            );
            await lib.addWork(
              const WorkDraft(title: 'Dune', creator: 'Frank Herbert'),
            );
          },
        );
        await tapText(tester, 'Works 3');
        await tester.enterText(find.byType(TextField).first, 'tro');
        await tester.pump(
          const Duration(milliseconds: 300),
        ); // the box searches once the reader pauses
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Sapiens', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('Troy', findRichText: true), findsOneWidget);
        expect(find.textContaining('Dune', findRichText: true), findsNothing);
        // only the work matched through a field the tile does not draw gets a line, and it is that field alone
        expect(
          find.textContaining('Series Trojan Cycle', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Series ', findRichText: true),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a slow search that finishes late does not overwrite a newer one',
      (tester) async {
        final slow = SlowLibrary()..betaGate = Completer<void>();
        await slow.addQuote(const QuoteDraft(text: 'alpha one'));
        await slow.addQuote(const QuoteDraft(text: 'beta one'));
        await tester.pumpWidget(
          MaterialApp(
            home: LibraryScreen(store: slow, picker: FakePicker()),
          ),
        );
        await tester.pumpAndSettle();
        // the reader pauses on "alpha" long enough for its search to start, and it is slow
        await tester.enterText(find.byType(TextField).first, 'alpha');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.enterText(find.byType(TextField).first, 'beta');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        // One search at a time: the newer one waits for the slow one, and the slow one's answer, already out of
        // date, is never shown; the list stays as it was until the newer answer comes.
        slow.gate.complete();
        await tester.pumpAndSettle();
        expect(find.text('beta one'), findsOneWidget);
        expect(find.text('alpha one'), findsOneWidget);
        slow.betaGate.complete();
        await tester.pumpAndSettle();
        expect(find.text('beta one'), findsOneWidget);
        expect(find.text('alpha one'), findsNothing);
      },
    );

    testWidgets(
      'the star favourites a quote, and Favourites keeps only those',
      (tester) async {
        await open(tester);
        await addQuote(tester, 'plain one');
        await addQuote(tester, 'loved one');
        await tester.tap(
          find.descendant(
            of: find.widgetWithText(Card, 'loved one'),
            matching: find.byTooltip('Favourite'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          (await lib.quotes(favouritesOnly: true)).single.text,
          'loved one',
        );
        await tapText(tester, 'Favourites');
        expect(find.text('loved one'), findsOneWidget);
        expect(find.text('plain one'), findsNothing);
      },
    );

    testWidgets('the Tag chip filters by a tag picked from the ones in use', (
      tester,
    ) async {
      await open(tester);
      await addQuote(tester, 'about rivers', tags: 'water');
      await addQuote(tester, 'about hills', tags: 'land');
      await tapText(tester, 'Tag');
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('#water'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('about rivers'), findsOneWidget);
      expect(find.text('about hills'), findsNothing);
      expect(find.text('#water'), findsWidgets);
    });

    testWidgets('a quote is opened, changed and saved', (tester) async {
      await open(tester);
      await addQuote(tester, 'before');
      await tapText(tester, 'before');
      // each field is edited where it stands, and saved by its own tick
      await tester.tap(find.byTooltip('Edit The words'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'after');
      await tester.tap(find.byTooltip('Save The words'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Colour'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('colour-blue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save Colour'));
      await tester.pumpAndSettle();
      final q = (await lib.quotes()).single;
      expect(q.text, 'after');
      expect(q.color, 'blue');
      expect(find.text('“after”'), findsOneWidget);
    });

    testWidgets(
      'delete asks first; keeping it changes nothing, deleting removes it',
      (tester) async {
        await open(tester);
        await addQuote(tester, 'doomed');
        await tapText(tester, 'doomed');
        await tester.tap(find.text('Delete this quote'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Keep it');
        expect(await lib.quotes(), hasLength(1));
        await tester.tap(find.text('Delete this quote'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();
        expect(await lib.quotes(), isEmpty);
        expect(find.textContaining('No quotes yet'), findsOneWidget);
      },
    );
  });

  group('works', () {
    testWidgets('a work is added, listed, and opened to its quotes', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Works 0');
      await tapAdd(tester, 'Add a work');
      await tester.enterText(field('Title'), 'Walden');
      await tester.enterText(field('Author'), 'Thoreau');
      await tester.enterText(field('Year'), '1854');
      await tapTick(tester, 'Save');
      expect(find.text('Walden'), findsOneWidget);
      expect(find.text('Thoreau · 1854'), findsOneWidget);
      expect(find.text('BOOK'), findsOneWidget);
      await tapText(tester, 'Walden');
      expect(find.text('No quotes saved'), findsOneWidget);
      await tapText(tester, 'Add a quote');
      await tester.enterText(field('The words'), 'Simplify.');
      await tester.pump();
      await tapTick(tester, 'Save');
      expect(find.text('Simplify.'), findsOneWidget);
      expect((await lib.quotes()).single.workId, isNotNull);
    });

    testWidgets('a year that is not a number is refused', (tester) async {
      await open(tester);
      await tapText(tester, 'Works 0');
      await tapAdd(tester, 'Add a work');
      await tester.enterText(field('Title'), 'X');
      await tester.enterText(field('Year'), 'nineteen');
      expect(
        tester.widget<TextField>(field('Year')).controller!.text,
        isEmpty,
        reason: 'words cannot be typed',
      );
      await tester.enterText(field('Year'), '13/1854');
      await tapTick(tester, 'Save');
      expect(
        find.widgetWithText(ProblemNote, 'There is no month 13.'),
        findsOneWidget,
      );
      expect(await lib.works(), isEmpty);
    });

    testWidgets('the creator is called what the kind of work calls it', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Works 0');
      await tapAdd(tester, 'Add a work');
      expect(field('Author'), findsOneWidget);
      await tapText(tester, 'Film');
      expect(field('Director'), findsOneWidget);
      await tapText(tester, 'Game');
      expect(field('Studio'), findsOneWidget);
    });

    testWidgets(
      'deleting a work says how many quotes go with it, and takes them',
      (tester) async {
        await open(
          tester,
          seed: (lib) async {
            final w = await lib.addWork(const WorkDraft(title: 'Walden'));
            await lib.addQuote(QuoteDraft(text: 'one', workId: w.id));
            await lib.addQuote(QuoteDraft(text: 'two', workId: w.id));
            await lib.addQuote(const QuoteDraft(text: 'kept, it has no work'));
          },
        );
        await tapText(tester, 'Works 1');
        await tapText(tester, 'Walden');
        await WorkPageRig.press(tester, 'Delete this work');
        expect(
          find.textContaining('Its 2 quotes are deleted with it'),
          findsOneWidget,
        );
        await tapText(tester, 'Delete');
        expect(await lib.works(), isEmpty);
        expect((await lib.quotes()).single.text, 'kept, it has no work');
      },
    );
  });

  group('share', () {
    Future<void> openShare(WidgetTester tester) async {
      // the top's own button, not the Share on each card: the highest on the screen
      final shares = find.byTooltip('Share').evaluate().toList()
        ..sort(
          (a, b) => tester
              .getRect(find.byWidget(a.widget))
              .top
              .compareTo(tester.getRect(find.byWidget(b.widget)).top),
        );
      await tester.tap(find.byWidget(shares.first.widget));
      await tester.pumpAndSettle();
    }

    testWidgets('an empty library has nothing to share, and says so', (
      tester,
    ) async {
      await open(tester);
      await openShare(tester);
      expect(find.text('There are no quotes to export yet.'), findsOneWidget);
      expect(find.text('Plain text'), findsNothing);
    });

    testWidgets('Share opens the share screen on every quote, and Markdown is '
        'the file the server imports', (tester) async {
      await open(
        tester,
        seed: (lib) async {
          final w = await lib.addWork(const WorkDraft(title: 'Walden'));
          await lib.addQuote(QuoteDraft(text: 'Simplify.', workId: w.id));
        },
      );
      await openShare(tester);
      expect(find.text('Markdown'), findsOneWidget);
      expect(
        find.text('Tippani quotes · 1 quote'),
        findsOneWidget,
        reason: 'what is sent',
      );
      // there is no picture of a library
      expect(find.text('Picture'), findsNothing);
      await tapText(tester, 'Markdown');
      expect(find.textContaining('title: Walden'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Share'));
      await tester.pumpAndSettle();
      expect(sharer.texts.single, contains('title: Walden\ntype: book'));
      expect(sharer.texts.single, contains('> Simplify.'));
    });

    testWidgets('Save writes tippani-library.md through the file picker', (
      tester,
    ) async {
      await open(
        tester,
        seed: (lib) => lib.addQuote(const QuoteDraft(text: 'A proverb.')),
      );
      await openShare(tester);
      await tapText(tester, 'Markdown');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(picker.saved.keys, ['tippani-library.md']);
      expect(picker.saved.values.single, contains('type: quotes'));
      expect(find.text('Saved.'), findsOneWidget);
    });

    testWidgets('the parts can be switched for several quotes, and the text '
        'follows', (tester) async {
      await open(
        tester,
        seed: (lib) async {
          await lib.addQuote(
            const QuoteDraft(text: 'One.', speaker: 'Ann', tags: ['a']),
          );
          await lib.addQuote(const QuoteDraft(text: 'Two.', speaker: 'Bob'));
        },
      );
      await openShare(tester);
      expect(find.text('Tippani quotes · 2 quotes'), findsOneWidget);
      // it opens on the importable Markdown, which keeps everything and has no parts to switch
      await tapText(tester, 'Plain text');
      String shown() =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text;
      expect(shown(), contains('“One.”'));
      expect(shown(), contains('— Ann'));
      expect(shown(), contains('— Bob'));
      await tester.tap(find.widgetWithText(FilterChip, 'Speaker'));
      await tester.pumpAndSettle();
      expect(shown(), isNot(contains('Ann')));
      await tapText(tester, 'WhatsApp');
      expect(shown(), contains('“One.”'));
    });

    testWidgets(
      'a work shares on its own, named for it, with only its quotes',
      (tester) async {
        await open(
          tester,
          seed: (lib) async {
            final w = await lib.addWork(const WorkDraft(title: 'A/B: C'));
            final other = await lib.addWork(const WorkDraft(title: 'Other'));
            await lib.addQuote(QuoteDraft(text: 'mine', workId: w.id));
            await lib.addQuote(QuoteDraft(text: 'not mine', workId: other.id));
          },
        );
        await tapText(tester, 'Works 2');
        await tapText(tester, 'A/B: C');
        await WorkPageRig.press(tester, 'Share');
        expect(find.text('Markdown'), findsOneWidget);
        expect(find.text('A/B: C · 1 quote'), findsOneWidget);
        await tapText(tester, 'Markdown');
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(picker.saved.keys, ['tippani-A-B- C.md']);
        expect(picker.saved.values.single, contains('> mine'));
        expect(picker.saved.values.single, isNot(contains('not mine')));
      },
    );
  });
}
