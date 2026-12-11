import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_screen.dart';

import '../support/memory_library.dart';

class _Link implements EngineLink {
  final calls = <String>[];
  final args = <List<Object?>>[];

  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {
    calls.add(fn);
    args.add(a);
  }
}

/// The Notes list as a reader meets it: every quote of the book, the ones found in this edition open it, the rest say so.
void main() {
  late ReaderController c;
  late _Link link;
  late MemoryLibrary lib;
  late Work work;

  Future<void> show(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Harbour Lamps'));
    await lib.addQuote(
      QuoteDraft(
        text: 'The lamps were lit at dusk, one by one.',
        workId: w.id,
        chapter: 'One: Harbour',
        color: 'blue',
        note: 'Lovely image',
        location: 'epubcfi(/6/4!/4/2/1:0)',
      ),
    );
    await lib.addQuote(
      QuoteDraft(
        text: 'Saved from the website, never marked in the book.',
        workId: w.id,
        color: 'pink',
      ),
    );
    work = w;
    link = _Link();
    c = ReaderController(
      link: link,
      memory: ReaderMemory(await SharedPreferences.getInstance()),
      bookKey: '${w.id}/EPUB',
      store: lib,
      workId: w.id,
    );
    c.onMessage(jsonEncode({'type': 'ready', 'title': 'H', 'toc': []}));
    await t.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ReaderNotesSheet(c: c, work: work),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'every quote of the book is listed, and one not in this edition says so',
    (t) async {
      await show(t);
      expect(
        find.text('The lamps were lit at dusk, one by one.'),
        findsOneWidget,
      );
      // the reader already names the book, so the card does not
      expect(find.text('Harbour Lamps'), findsNothing);
      expect(
        find.text('Saved from the website, never marked in the book.'),
        findsOneWidget,
      );
      expect(find.textContaining('Not found in this edition'), findsOneWidget);
    },
  );

  testWidgets('pressing a note found in this edition opens the book there', (
    t,
  ) async {
    await show(t);
    await t.tap(find.text('The lamps were lit at dusk, one by one.'));
    await t.pump();
    final i = link.calls.lastIndexOf('goTo');
    expect(i, isNonNegative);
    expect(link.args[i].single, 'epubcfi(/6/4!/4/2/1:0)');
  });

  testWidgets('a colour narrows the list', (t) async {
    await show(t);
    await t.drag(find.byType(ListView).first, const Offset(-200, 0));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('pink ·'));
    await t.pumpAndSettle();
    expect(find.text('The lamps were lit at dusk, one by one.'), findsNothing);
    expect(
      find.text('Saved from the website, never marked in the book.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'the reading settings fit a small phone with large text, and a theme can be chosen',
    (t) async {
      await show(t);
      await t.binding.setSurfaceSize(const Size(320, 640));
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(body: ReaderStyleSheet(c: c)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.text('Sepia'));
      await t.pumpAndSettle();
      expect(c.style.theme, 'sepia');
    },
  );

  testWidgets(
    'the tap zones can be switched off once the page can be turned another way, and not before',
    (t) async {
      await show(t);
      final ready = c;
      // a book still opening
      c = ReaderController(
        link: link,
        memory: ReaderMemory(await SharedPreferences.getInstance()),
        bookKey: '1/EPUB',
        store: lib,
        workId: ready.workId,
      );
      Future<void> style() async {
        await t.pumpWidget(
          L10nScope(
            l10n: L10n(deviceLanguage: 'en'),
            child: MaterialApp(
              home: Scaffold(body: ReaderStyleSheet(c: c)),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      // the book has not said it is ready: swiping and the slider are not there yet
      await style();
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('tap-zones-switch')),
        300,
      );
      await t.tap(find.byKey(const ValueKey('tap-zones-switch')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('stay on'), findsOneWidget);
      expect(c.style.tapZones, isNot('off'));

      c.onMessage(jsonEncode({'type': 'ready', 'title': 'H', 'toc': []}));
      await style();
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('tap-zones-switch')),
        300,
      );
      await t.tap(find.byKey(const ValueKey('tap-zones-switch')));
      await t.pumpAndSettle();
      expect(c.style.tapZones, 'off');
    },
  );
}
