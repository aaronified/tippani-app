import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/anthologies/anthologies.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/cover_cache.dart' show WorkCover;
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/anthologies_screen.dart';
import 'package:tippani/screens/filtered_quotes_screen.dart';
import 'package:tippani/screens/prefs_screens.dart';
import 'package:tippani/screens/quote_chips_row.dart' show PersonChip;
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/screens/work_read_screen.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/theme/top_bar.dart' show TopBarUnit;
import 'package:tippani/tools/quote_context.dart';

import '../support/fake_anthologies.dart';
import '../support/fake_preferences.dart';
import '../support/memory_library.dart';

// The quote sheet and the screens a quote is read on: what is in reach, what a thing is called, and which side of the
// page a right-to-left quote keeps to.

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

/// A server with nothing stored around any quote.
class _NoContext implements QuoteContextSource {
  @override
  Future<QuoteContext?> fetch(
    Quote quote,
    Work? work, {
    int? before,
    int? after,
  }) async => null;
}

const _arabic = 'إنما الأمم الأخلاق ما بقيت.';

Future<void> _phone(WidgetTester t, {double height = 860}) async {
  t.view.physicalSize = Size(412, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _show(WidgetTester t, Widget home) async {
  await t.pumpWidget(MaterialApp(home: home));
  await t.pumpAndSettle();
}

Future<void> _sheet(
  WidgetTester t,
  MemoryLibrary lib,
  Quote q, {
  double height = 860,
}) async {
  await _phone(t, height: height);
  await _show(t, QuoteScreen(store: lib, quoteId: q.id, picker: _NoPicker()));
}

/// A quote from a work, with the sheet for it open.
Future<Quote> _quoteFrom(
  WidgetTester t, {
  String title = 'Dracula',
  String creator = 'Bram Stoker',
  WorkKind kind = WorkKind.book,
  String text = 'Listen to them, the children of the night.',
  String speaker = 'Count Dracula',
  String language = '',
  double height = 1600,
}) async {
  final lib = MemoryLibrary();
  final w = await lib.addWork(
    WorkDraft(title: title, creator: creator, kind: kind),
  );
  final q = await lib.addQuote(
    QuoteDraft(text: text, workId: w.id, speaker: speaker, language: language),
  );
  await _sheet(t, lib, q, height: height);
  return q;
}

Future<void> _done(WidgetTester t) => t.pumpWidget(const SizedBox());

/// The words of the quote on its sheet, as they are printed.
Finder _words() => find
    .descendant(
      of: find.byKey(const ValueKey('quote-words')),
      matching: find.byType(Text),
    )
    .first;

Rect _bar(WidgetTester t) => t.getRect(find.byKey(const ValueKey('quote-bar')));

void main() {
  group('reading a work straight through', () {
    Future<void> open(WidgetTester t) async {
      await _phone(t);
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Walden'));
      for (var i = 1; i <= 30; i++) {
        await lib.addQuote(QuoteDraft(text: 'Passage $i.', workId: w.id));
      }
      final quotes = await lib.quotes(workId: w.id);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WorkReadScreen(work: w, quotes: quotes),
                ),
              ),
              child: const Text('Read'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Read'));
      await t.pumpAndSettle();
    }

    testWidgets(
      'the size and the switches are in the bar, and the page passes under it',
      (t) async {
        await open(t);
        final bar = find.byType(TopBarUnit);
        for (final control in [
          find.text('Walden'),
          find.byType(Slider),
          find.text('Translations'),
          find.text('My notes'),
          find.byType(BackButton),
        ]) {
          expect(
            find.descendant(of: bar, matching: control),
            findsOneWidget,
            reason: '$control',
          );
        }
        final under = t.getRect(find.text('My notes')).bottom;
        // nothing is read over at rest
        final quotes = find.textContaining('Passage');
        expect(t.getRect(quotes.first).top, greaterThan(under));
        // and the words run on up behind the bar, not to a seam under it
        expect(t.getRect(find.byType(ListView)).top, 0);
        await t.drag(find.byType(ListView), const Offset(0, -300));
        await t.pumpAndSettle();
        expect(t.getRect(quotes.first).top, lessThan(under));
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
        expect(find.text('Read'), findsOneWidget);
      },
    );
  });

  group('a long quote on its sheet', () {
    final long = 'It was a bright cold day in April. ' * 120;

    testWidgets('is folded, so what can be done with it stays in reach', (
      t,
    ) async {
      final lib = MemoryLibrary();
      final q = await lib.addQuote(QuoteDraft(text: long.trim()));
      await _sheet(t, lib, q);
      expect(find.text('Show more'), findsOneWidget);
      for (final action in ['Copy', 'Share', 'Read aloud']) {
        expect(t.getRect(find.text(action)).bottom, lessThan(860));
      }
      final folded = t.getSize(_words()).height;
      await t.tap(find.text('Show more'));
      await t.pumpAndSettle();
      expect(t.getSize(_words()).height, greaterThan(folded * 3));
      expect(find.text('Show less'), findsOneWidget);
      await _done(t);
    });

    testWidgets('is edited whole, and a short one has nothing to unfold', (
      t,
    ) async {
      final lib = MemoryLibrary();
      final q = await lib.addQuote(QuoteDraft(text: long.trim()));
      await _sheet(t, lib, q);
      await t.tap(find.byTooltip('Edit The words'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        long.trim(),
      );
      await _done(t);
      final short = await lib.addQuote(const QuoteDraft(text: 'Simplify.'));
      await _sheet(t, lib, short);
      expect(find.text('Show more'), findsNothing);
      await _done(t);
    });
  });

  group('the fields of a quote sheet', () {
    testWidgets(
      'the speaker is called Speaker, on the page and to a screen reader',
      (t) async {
        final semantics = t.ensureSemantics();
        await _quoteFrom(t);
        expect(find.text('SPEAKER'), findsOneWidget);
        expect(find.text('CHARACTER'), findsNothing);
        expect(
          t.getSemantics(find.text('Count Dracula')).label,
          startsWith('Speaker Count Dracula'),
        );
        expect(find.byTooltip('Edit Speaker'), findsOneWidget);
        await _done(t);
        semantics.dispose();
      },
    );

    testWidgets('with no speaker it says so as any empty field does', (
      t,
    ) async {
      await _quoteFrom(t, speaker: '');
      expect(find.text('No one'), findsNothing);
      await t.tap(find.byTooltip('Edit Speaker'));
      await t.pumpAndSettle();
      expect(find.text('Who said it'), findsNothing);
      await _done(t);
    });

    testWidgets('the form asks for the Speaker by the same name', (t) async {
      await _phone(t, height: 1600);
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Dracula'));
      final q = await lib.addQuote(QuoteDraft(text: 'Simplify.', workId: w.id));
      await _show(t, QuoteFormScreen(store: lib, quote: q));
      expect(find.widgetWithText(TextField, 'Speaker'), findsOneWidget);
      expect(find.text('Who said it'), findsNothing);
      await _done(t);
    });

    testWidgets('Author stands as far above its name as Speaker does', (
      t,
    ) async {
      await _quoteFrom(t);
      double gap(String caption, String name) =>
          t
              .getRect(
                find.ancestor(
                  of: find.text(name),
                  matching: find.byType(PersonChip),
                ),
              )
              .top -
          t.getRect(find.text(caption)).bottom;
      expect(
        gap('AUTHOR', 'Bram Stoker'),
        moreOrLessEquals(gap('SPEAKER', 'Count Dracula'), epsilon: 0.5),
      );
      await _done(t);
    });

    testWidgets('the note is headed once', (t) async {
      await _quoteFrom(t);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('YOUR NOTE'), findsNothing);
      await _done(t);
    });

    testWidgets('a film is shown by its own picture, not a book', (t) async {
      await _quoteFrom(
        t,
        title: 'The General',
        creator: 'Buster Keaton',
        kind: WorkKind.film,
      );
      final row = find.widgetWithText(ListTile, 'The General');
      expect(
        find.descendant(of: row, matching: find.byType(WorkCover)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byIcon(Ti.book2)),
        findsNothing,
      );
      await _done(t);
    });
  });

  group('a right-to-left quote keeps its colour bar where it starts', () {
    testWidgets('on its sheet, with the pencil at the far end', (t) async {
      await _quoteFrom(t, text: _arabic, language: 'ar');
      final words = t.getRect(_words());
      final pencil = t.getRect(find.byTooltip('Edit The words'));
      expect(_bar(t).left, greaterThanOrEqualTo(words.right));
      expect(pencil.right, lessThanOrEqualTo(words.left));
      await _done(t);
    });

    testWidgets('and a left-to-right one stays as it was', (t) async {
      await _quoteFrom(t);
      final words = t.getRect(_words());
      expect(_bar(t).right, lessThanOrEqualTo(words.left));
      expect(
        t.getRect(find.byTooltip('Edit The words')).left,
        greaterThanOrEqualTo(words.right),
      );
      await _done(t);
    });

    testWidgets('on a card in a list', (t) async {
      await _phone(t);
      final lib = MemoryLibrary();
      await lib.addQuote(
        const QuoteDraft(text: _arabic, language: 'ar', tags: ['one']),
      );
      await _show(
        t,
        FilteredQuotesScreen(
          store: lib,
          picker: _NoPicker(),
          title: 'One',
          tag: 'one',
        ),
      );
      final words = t.getRect(find.textContaining('بقيت', findRichText: true));
      // the words keep to the right of the card, the bar right of them
      expect(_bar(t).left, greaterThanOrEqualTo(words.right - 0.5));
      await _done(t);
    });

    testWidgets('in an anthology, with the menu at the far end', (t) async {
      await _phone(t);
      final service = FakeAnthologies();
      final a = service.seed('Right to left');
      service.put(
        a.id,
        const AnthologyEntry(
          kind: 'book',
          itemId: 1,
          quote: _arabic,
          note: '',
          source: '',
          credit: 'Ann',
          color: 'blue',
          language: 'ar',
          locator: '',
        ),
      );
      await _show(t, AnthologyScreen(service: service, id: a.id));
      final words = find.textContaining('بقيت', findRichText: true);
      final card = find.ancestor(
        of: words,
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.decoration is BoxDecoration,
        ),
      );
      final border =
          (t.widget<Container>(card.first).decoration! as BoxDecoration).border!
              as Border;
      expect(border.right.width, 6);
      expect(border.left, BorderSide.none);
      // the card's own menu, not the bar's
      final menu = find.descendant(
        of: card.first,
        matching: find.byType(IconButton),
      );
      expect(
        t.getRect(menu.first).right,
        lessThanOrEqualTo(t.getRect(words).left),
      );
      await _done(t);
    });
  });

  group('where a quote is', () {
    for (final (kind, label, by) in [
      (WorkKind.book, 'Book', 'Author'),
      (WorkKind.film, 'Film', 'Director'),
    ]) {
      testWidgets('names a ${kind.name} by what it is and who made it', (
        t,
      ) async {
        await _phone(t);
        final lib = MemoryLibrary();
        final w = await lib.addWork(
          WorkDraft(title: 'The General', creator: 'Buster Keaton', kind: kind),
        );
        final q = await lib.addQuote(
          QuoteDraft(text: 'Simplify.', workId: w.id, location: '22'),
        );
        await _show(
          t,
          ContextScope(
            source: _NoContext(),
            child: QuoteContextScreen(quote: q, work: w),
          ),
        );
        await t.tap(find.byType(ActionChip));
        await t.pumpAndSettle();
        // each name on the line of what it is
        for (final (name, value) in [
          (label, 'The General'),
          (by, 'Buster Keaton'),
        ]) {
          final labelled = find.text(name);
          expect(labelled, findsOneWidget);
          expect(
            t.getRect(labelled).top,
            moreOrLessEquals(t.getRect(find.text(value).last).top, epsilon: 2),
          );
        }
        await _done(t);
      });
    }
  });

  group('line height and length', () {
    testWidgets('are sliders in words, with the sample beside them', (t) async {
      await _phone(t, height: 1600);
      final prefs = FakePreferences();
      await _show(
        t,
        PrefsScope(
          source: prefs,
          child: const Scaffold(
            body: SingleChildScrollView(child: TextSettings()),
          ),
        ),
      );
      final sample = t.getRect(find.byKey(const ValueKey('reading-sample')));
      expect(
        sample.top,
        greaterThan(t.getRect(find.text('Quote size')).bottom),
      );
      expect(sample.bottom, lessThan(t.getRect(find.text('Line height')).top));
      expect(find.text("The app's own"), findsOneWidget);
      expect(find.text('The full width'), findsOneWidget);

      final sliders = find.byType(Slider);
      expect(sliders, findsNWidgets(4));
      await t.drag(sliders.at(2), const Offset(500, 0));
      await t.pumpAndSettle();
      expect(find.text('Loose'), findsOneWidget);
      expect(prefs.prefs.quoteLeading, 190);
      await t.drag(sliders.at(3), const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(find.text('Narrow'), findsOneWidget);
      expect(prefs.prefs.quoteMeasure, 45);
      // nothing opened over the sample while they were chosen
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.textContaining('%'), findsNWidgets(2)); // the two sizes
      await _done(t);
    });

    testWidgets('a value no step offers stands at the nearest', (t) async {
      await _phone(t, height: 1600);
      await _show(
        t,
        PrefsScope(
          source: FakePreferences({'quoteLeading': 150, 'quoteMeasure': 70}),
          child: const Scaffold(
            body: SingleChildScrollView(child: TextSettings()),
          ),
        ),
      );
      expect(find.text('Snug'), findsOneWidget);
      expect(find.text('Wide'), findsOneWidget);
      await _done(t);
    });
  });
}
