import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/capture/page_adjuster.dart';
import 'package:tippani/checks/checks_service.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/screens/adjust_screen.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/listen/continue_row.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/screens/shelf_card.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/tools/quote_context.dart';
import 'package:tippani/widgets/message_bar.dart';
import 'package:tippani/widgets/problem_note.dart';

import '../support/fake_abs.dart';
import '../support/fake_checks.dart';
import '../support/fake_console.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

// Small layout and wording leftovers (issues #431, #418, #422, #425 and #429).

Future<void> _show(
  WidgetTester t,
  Widget home, {
  Size size = const Size(360, 640),
  double scale = 1,
  String language = 'en',
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  // the bundled Bengali is read from the assets, which is real input and output
  final l10n = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: language)..use(language);
    await l.loaded;
    return l;
  }))!;
  Tr.current = l10n;
  addTearDown(() => Tr.current = null);
  await t.pumpWidget(
    L10nScope(
      l10n: l10n,
      child: MaterialApp(
        theme: buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown)),
        builder: (context, child) => AppMessenger(child: child!),
        home: home,
      ),
    ),
  );
  addTearDown(() => t.pumpWidget(const SizedBox()));
  await t.pumpAndSettle();
}

class _Lines implements QuoteContextSource {
  @override
  Future<QuoteContext?> fetch(
    Quote quote,
    Work? work, {
    int? before,
    int? after,
  }) async => QuoteContext(
    before: '',
    body: quote.text,
    after: '',
    unit: 'paragraph',
    shownBefore: 0,
    shownAfter: 0,
    storedBefore: 0,
    storedAfter: 0,
    boundBefore: false,
    boundAfter: false,
  );
}

class _Adjuster implements PageAdjuster {
  @override
  Future<PageGuess> analyse(String path) async => const PageGuess(
    width: 300,
    height: 400,
    angle: 0,
    crop: Rect.fromLTRB(0.1, 0.1, 0.9, 0.9),
  );

  @override
  Future<String> render(String path, double angle, Rect crop) async => path;
}

FakeImports _imports() => FakeImports()
  ..staging = const Staging(
    pending: 1,
    total: 1,
    batches: [],
    works: [
      StagedWork(
        id: 4,
        batchId: 1,
        kind: 'book',
        title: 'Walden',
        author: '',
        year: 0,
        quotes: 1,
        targetId: 0,
        targetTitle: '',
        targetYear: 0,
        ambiguous: false,
        pinned: false,
      ),
    ],
    quotes: [
      StagedQuote(
        id: 11,
        workId: 4,
        text: 'Simplify, simplify.',
        note: '',
        translation: '',
        color: 'yellow',
        favorite: false,
        chapter: '',
        location: '',
        character: '',
        actor: '',
        timestamp: '',
        tags: [],
      ),
    ],
  );

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('a finished read\'s row fits the screen at $scale times the '
        'text', (t) async {
      await _show(
        t,
        Scaffold(
          body: SingleChildScrollView(
            child: ShelfCard(
              work: Work(
                id: 1,
                kind: WorkKind.book,
                title: 'Walden',
                creator: 'Thoreau',
                year: 1854,
                language: '',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
                serverId: 3,
                details: const WorkDetails(
                  status: 'completed',
                  reads: [
                    ReadEntry(
                      id: 11,
                      startedAt: '2016-01-03',
                      finishedAt: '2016-01-28',
                      outcome: 'abandoned',
                    ),
                  ],
                ),
              ),
              store: MemoryLibrary(),
              onChanged: () {},
            ),
          ),
        ),
        scale: scale,
      );
      expect(t.takeException(), isNull);
      for (final date in ['3 January 2016', '28 January 2016']) {
        expect(t.getRect(find.text(date)).right, lessThanOrEqualTo(360));
      }
      expect(t.getRect(find.text('Abandoned').last).right, lessThan(360));
    });
  }

  testWidgets(
    'Continue listening\'s menu says the whole title, and its answers '
    'are still reached',
    (t) async {
      const title =
          'Sapiens: A Brief History of Humankind and of Everything That Came '
          'Before It, Told Again From the Very Beginning With New Notes';
      SharedPreferences.setMockInitialValues({});
      final abs = FakeAbs();
      ((abs.book['media']! as Map)['metadata']! as Map)['title'] = title;
      final connected = await connectedAbs(abs, account: 'phone');
      final player = ListenController(FakeListenBackend());
      final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
      await prefs.load();
      final kit = ListenKit(
        abs: connected.account,
        player: player,
        prefs: prefs,
      );
      await _show(
        t,
        Scaffold(
          body: SingleChildScrollView(child: ContinueListeningRow(kit: kit)),
        ),
        scale: 2,
      );
      await t.longPress(find.byType(InkWell).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final said = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(title),
          ),
          matching: find.byType(RichText),
        ),
      );
      expect(said.didExceedMaxLines, isFalse);
      await t.ensureVisible(find.text('Reset progress'));
      await t.pumpAndSettle();
      expect(find.text('Reset progress').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('a long chapter in Where this is keeps its page number at normal '
      'text', (t) async {
    const chapter = 'The Chapter Where Everything About Economy Is Explained';
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    final q = await lib.addQuote(
      QuoteDraft(
        text: 'Simplify.',
        workId: w.id,
        chapter: chapter,
        location: '22',
      ),
    );
    await _show(
      t,
      ContextScope(
        source: _Lines(),
        child: QuoteContextScreen(quote: q, work: w),
      ),
    );
    final place = find.text('$chapter · p. 22');
    expect(
      t
          .renderObject<RenderParagraph>(
            find.descendant(of: place, matching: find.byType(RichText)),
          )
          .didExceedMaxLines,
      isFalse,
    );
    await t.tap(place);
    await t.pumpAndSettle();
    expect(find.text('Where this is'), findsOneWidget);
  });

  testWidgets('a pending quote with no words brings the reason into view on '
      'Save', (t) async {
    await _show(t, StagingScreen(service: _imports()), scale: 1.75);
    await t.tap(find.text('Simplify, simplify.'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'Simplify, simplify.'),
      '',
    );
    await t.pump();
    // to the end of the form, far below the words
    await t.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -4000),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.byType(ProblemNote).hitTestable(), findsOneWidget);
  });

  testWidgets('Accept all counts with টা in Bengali', (t) async {
    final checks = FakeChecks()
      ..corrected = const CorrectionsScan(
        proposals: [
          Correction(
            kind: 'book',
            id: 8,
            workId: 2,
            workTitle: 'Walden',
            quote: 'I went to the woods',
            proposed: 'I went to the woods.',
            from: 'kindle',
            to: 'epub',
            bucket: 'punctuation',
            edited: false,
          ),
        ],
        wrongFile: [],
      );
    await _show(
      t,
      ChecksScreen(
        checks: checks,
        imports: FakeImports(),
        picker: FakePicker(),
      ),
      size: const Size(412, 915),
      language: 'bn',
    );
    await t.ensureVisible(find.text('সংশোধন'));
    await t.pumpAndSettle();
    await t.tap(find.text('সংশোধন'));
    await t.pumpAndSettle();
    expect(find.text('সব 1টা মানুন'), findsOneWidget);
  });

  test('a series merge counts more than one book in the plural', () {
    expect(
      trn('app.series.merged', 2, {'series': 'Mythos'}),
      '2 books moved into Mythos.',
    );
  });

  testWidgets('every role chip in People is a plural', (t) async {
    final console = FakeConsole()
      ..peopleRows = [
        for (final (i, role) in const [
          'translator',
          'editor',
          'studio',
          'publisher',
        ].indexed)
          PersonRecord(
            id: i + 1,
            name: 'Ann',
            kinds: [role],
            works: 1,
            quotes: 1,
          ),
      ];
    await _show(
      t,
      PeopleConsoleScreen(console: console, onFilter: (_) {}),
      size: const Size(900, 900),
    );
    for (final chip in ['Translators', 'Editors', 'Studios', 'Publishers']) {
      expect(find.widgetWithText(FilterChip, chip), findsOneWidget);
    }
  });

  testWidgets('with a message on a small phone at large text the adjuster '
      'keeps a picture and both answers', (t) async {
    await _show(
      t,
      AdjustScreen(imagePath: '/no/page.jpg', adjuster: _Adjuster()),
      scale: 2,
    );
    ScaffoldMessenger.of(t.element(find.byType(Slider))).showSnackBar(
      SnackBar(
        // short: the test's font is far wider than the app's
        content: const Text('Deleted'),
        action: SnackBarAction(label: 'Undo', onPressed: () {}),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final bar = t.getRect(
      find
          .descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Material),
          )
          .first,
    );
    for (final answer in ['Use this', 'Use as is']) {
      expect(find.text(answer).hitTestable(), findsOneWidget);
      expect(t.getRect(find.text(answer)).bottom, lessThan(bar.top));
    }
    expect(
      t.getSize(find.byKey(const Key('adjust-stage'))).height,
      greaterThan(90),
    );
    // the turn slider is still the first of the controls
    expect(find.byType(Slider).hitTestable(), findsOneWidget);
  });
}
