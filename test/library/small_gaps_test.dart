import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/add_kind.dart';
import 'package:tippani/screens/board_screen.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/screens/library_widgets.dart' show QuoteTile;
import 'package:tippani/screens/quote_card.dart';
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/screens/tags_screen.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/quote_context.dart';
import 'package:tippani/widgets/problem_note.dart';

import '../support/fake_checks.dart';
import '../support/memory_library.dart';

// Small gaps left on tags, boards, speaker naming, right-to-left bars and form errors (issues 368, 370 and 372).

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

class _Tags implements TagService {
  @override
  bool get available => true;

  @override
  Future<List<ServerTag>> list() async => [
    const ServerTag(id: 1, name: 'sea', color: 'blue', style: '', quotes: 1),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

const _arabic = 'العلم نور والجهل ظلام.';
const _english = 'Simplify, simplify.';

final _scheme = ColorScheme.fromSeed(seedColor: Colors.brown);

Future<void> _show(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412, 915);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(_scheme), home: home));
  await t.pumpAndSettle();
}

StagedQuote _staged(int id, String text, {String who = ''}) => StagedQuote(
  id: id,
  workId: 4,
  text: text,
  note: '',
  translation: '',
  color: 'yellow',
  favorite: false,
  chapter: '',
  location: '',
  character: who,
  actor: '',
  timestamp: '',
  tags: const [],
);

FakeImports _imports() => FakeImports()
  ..staging = Staging(
    pending: 2,
    total: 2,
    batches: const [],
    works: const [
      StagedWork(
        id: 4,
        batchId: 1,
        kind: 'book',
        title: 'Walden',
        author: '',
        year: 0,
        quotes: 2,
        targetId: 0,
        targetTitle: '',
        targetYear: 0,
        ambiguous: false,
        pinned: false,
      ),
    ],
    quotes: [
      _staged(11, _arabic),
      _staged(12, _english, who: 'Thoreau'),
    ],
  );

/// The colour bar of the box round [words]: whether it is on the left and on the right.
(bool, bool) _bar(WidgetTester t, String words) {
  final box = find.ancestor(
    of: find.textContaining(words),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).border is Border,
    ),
  );
  final border =
      (t.widget<Container>(box.first).decoration! as BoxDecoration).border!
          as Border;
  return (border.left != BorderSide.none, border.right != BorderSide.none);
}

void main() {
  testWidgets('the tag sheet names its styles in the app\'s language', (
    t,
  ) async {
    final bn = (await t.runAsync(() async {
      final l = L10n(deviceLanguage: 'bn')..use('bn');
      await l.loaded;
      return l;
    }))!;
    Tr.current = bn;
    addTearDown(() => Tr.current = null);
    final lib = MemoryLibrary();
    await lib.addQuote(const QuoteDraft(text: 'One', tags: ['sea']));
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      L10nScope(
        l10n: bn,
        child: MaterialApp(
          theme: buildTheme(_scheme),
          home: TagsScreen(store: lib, picker: _Picker(), service: _Tags()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Ti.dotsVertical));
    await t.pumpAndSettle();
    await t.tap(find.text(bn.tr('app.tags.colour_and_style')));
    await t.pumpAndSettle();
    for (final word in ['স্টিকার', 'ব্যানার', 'নিশান', 'টেপ', 'রিল']) {
      expect(find.widgetWithText(ChoiceChip, word), findsOneWidget);
    }
    expect(find.text('flyout'), findsNothing);
  });

  testWidgets('a board with quotes adds another from its top', (t) async {
    final lib = MemoryLibrary();
    final board = await lib.addBoard('Kitchen');
    await lib.addQuote(QuoteDraft(text: 'Salt last.', boardId: board.id));
    await _show(t, BoardScreen(store: lib, boardId: board.id));

    await t.tap(find.byTooltip('Add a quote'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'The words'),
      'Taste twice.',
    );
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();

    expect(await lib.quotes(boardId: board.id), hasLength(2));
    expect(find.text('2 quotes'), findsOneWidget);
  });

  testWidgets('a board name the bar cannot hold is printed whole under it', (
    t,
  ) async {
    const name = 'Sayings my grandmother kept in a tin box by the stove';
    final lib = MemoryLibrary();
    final board = await lib.addBoard(name);
    await lib.addQuote(QuoteDraft(text: 'Salt last.', boardId: board.id));
    await _show(t, BoardScreen(store: lib, boardId: board.id));
    expect(find.text(name), findsNWidgets(2));
  });

  testWidgets('with no tags there is nothing to sort', (t) async {
    await _show(t, TagsScreen(store: MemoryLibrary(), picker: _Picker()));
    expect(find.text('No tags yet.'), findsOneWidget);
    expect(find.byTooltip('Sort'), findsNothing);
  });

  group('quotes filtered by a tag show it first', () {
    Future<void> open(WidgetTester t) async {
      final lib = MemoryLibrary();
      await lib.addQuote(
        const QuoteDraft(text: _english, tags: ['nature', 'zeal']),
      );
      await _show(
        t,
        LibraryScreen(
          store: lib,
          picker: _Picker(),
          section: LibrarySection.quotes,
        ),
      );
      expect(x(t, '#nature'), lessThan(x(t, '#zeal')));
    }

    testWidgets('chosen from the filter', (t) async {
      await open(t);
      await t.tap(find.widgetWithText(InputChip, 'Tag'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ListTile, '#zeal'));
      await t.pumpAndSettle();
      expect(x(t, '#zeal'), lessThan(x(t, '#nature')));
    });

    testWidgets('typed into the search', (t) async {
      await open(t);
      await t.enterText(find.byType(TextField).first, 'tag:zeal');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(x(t, '#zeal'), lessThan(x(t, '#nature')));
    });
  });

  group('a quote waiting to be imported', () {
    testWidgets('asks for its Speaker, as a kept quote does', (t) async {
      await _show(t, StagingScreen(service: _imports()));
      await t.tap(find.textContaining('Simplify'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.widgetWithText(TextField, 'Actor'),
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      expect(find.widgetWithText(TextField, 'Speaker'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Character'), findsNothing);
    });

    testWidgets('has its colour bar where its words start', (t) async {
      await _show(t, StagingScreen(service: _imports()));
      expect(_bar(t, _arabic), (false, true));
      expect(_bar(t, _english), (true, false));
      // the ticks stay in one column
      expect(
        t.getTopLeft(find.byType(Checkbox).at(1)).dx,
        t.getTopLeft(find.byType(Checkbox).at(2)).dx,
      );
    });
  });

  for (final (words, name, right) in [
    (_arabic, 'an Arabic', true),
    (_english, 'an English', false),
  ]) {
    testWidgets('where $name quote is, its bar is where its words start', (
      t,
    ) async {
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Walden'));
      final q = await lib.addQuote(QuoteDraft(text: words, workId: w.id));
      await _show(
        t,
        ContextScope(
          source: _Lines(),
          child: QuoteContextScreen(quote: q, work: w),
        ),
      );
      expect(_bar(t, words), (!right, right));
    });

    testWidgets('$name passage card has its bar where its words start', (
      t,
    ) async {
      final lib = MemoryLibrary();
      final q = await lib.addQuote(QuoteDraft(text: words));
      await _show(
        t,
        Scaffold(
          body: QuoteCard(quote: q, work: null, show: const {'quote'}),
        ),
      );
      final bar = t.getRect(
        find.byWidgetPredicate(
          (w) => w is Container && w.constraints?.maxWidth == 8,
        ),
      );
      final card = t.getRect(find.byType(QuoteCard));
      expect(right ? bar.right : bar.left, right ? card.right : card.left);
    });
  }

  testWidgets('a quote form that cannot save says why as other screens do', (
    t,
  ) async {
    await _show(t, QuoteFormScreen(store: MemoryLibrary(), kind: AddKind.book));
    await t.enterText(find.widgetWithText(TextField, 'The words'), _english);
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    expect(
      find.widgetWithText(ProblemNote, 'Choose the work this line is from.'),
      findsOneWidget,
    );
  });

  testWidgets('a work form that cannot save says why as other screens do', (
    t,
  ) async {
    await _show(t, WorkFormScreen(store: MemoryLibrary()));
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Walden');
    await t.enterText(find.widgetWithText(TextField, 'Year'), '13/1854');
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    expect(
      find.widgetWithText(ProblemNote, 'There is no month 13.'),
      findsOneWidget,
    );
  });
}

/// How far across [text] starts on a quote's card.
double x(WidgetTester t, String text) => t
    .getTopLeft(
      find.descendant(of: find.byType(QuoteTile), matching: find.text(text)),
    )
    .dx;
