import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/checks/checks_service.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/admin_jobs_screen.dart';
import 'package:tippani/screens/admin_sources_screen.dart';
import 'package:tippani/screens/board_screen.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/fake_admin.dart';
import '../support/fake_checks.dart';
import '../support/fake_console.dart';
import '../support/fake_metadata.dart';
import '../support/memory_library.dart';

/// What a reader with the app in Bengali sees on the screens issue 340 names: no English of the app's own, and one
/// word, উদ্ধৃতি, for a quote (উক্তি is kept for a quote on its own, which is what the Quotes tab and boards hold).
/// The reader's own data (titles, names, their words) stays as written.

/// Puts [screen] on a tall phone with the app set to Bengali. The bundled Bengali is read from the assets, which is
/// real input and output.
Future<void> open(WidgetTester t, Widget screen) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final bn = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: 'bn')..use('bn');
    await l.loaded;
    return l;
  }))!;
  Tr.current = bn;
  addTearDown(() => Tr.current = null);
  await t.pumpWidget(
    L10nScope(
      l10n: bn,
      child: MaterialApp(home: screen),
    ),
  );
  await t.pumpAndSettle();
}

class _Picker implements BackupPicker {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _People implements PeopleService {
  @override
  bool get available => true;

  @override
  Future<PersonDetail?> person(int id) async => const PersonDetail(
    id: 3,
    name: 'M. X.',
    kinds: ['author', 'translator'],
    credits: [
      PersonCredit(
        kind: 'book',
        workId: 1,
        title: 'Walden',
        role: 'author',
        year: 1854,
      ),
      PersonCredit(
        kind: 'book',
        workId: 2,
        title: 'Kim',
        role: 'translator',
        year: 1901,
      ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tools implements ServerTools {
  @override
  bool get available => true;

  @override
  Future<LibraryStats> stats() async => LibraryStats.fromJson({
    'quotes': 3,
    'books': 2,
    'timeline': [
      {'year': 1854, 'works': 1, 'quotes': 3},
      {'year': 1999, 'works': 1, 'quotes': 1},
    ],
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A library with one book (its language kept as the code "bn") holding a quote noted in December 2026.
Future<(MemoryLibrary, Work)> _library() async {
  final lib = MemoryLibrary(clock: () => DateTime(2026, 12, 18, 14));
  final book = await lib.addWork(
    const WorkDraft(
      title: 'Walden',
      kind: WorkKind.book,
      year: 1854,
      language: 'bn',
    ),
  );
  await lib.addQuote(QuoteDraft(text: 'Simplify.', workId: book.id));
  return (lib, book);
}

void main() {
  testWidgets('a person page says who they are in Bengali', (t) async {
    await open(
      t,
      PeopleServiceScope(
        service: _People(),
        child: Scaffold(
          body: PersonScreen(id: 3, name: 'M. X.', onFilter: (_) {}),
        ),
      ),
    );
    expect(find.text('লেখক · অনুবাদক'), findsOneWidget);
    expect(find.text('লেখক · 1854'), findsOneWidget);
    expect(find.text('অনুবাদক · 1901'), findsOneWidget);
  });

  testWidgets('the people console\'s role chips are Bengali', (t) async {
    final console = FakeConsole()
      ..peopleRows = [
        const PersonRecord(
          id: 1,
          name: 'M. X.',
          kinds: ['translator', 'editor'],
          works: 1,
          quotes: 1,
        ),
      ];
    await open(t, PeopleConsoleScreen(console: console, onFilter: (_) {}));
    expect(find.widgetWithText(FilterChip, 'অনুবাদক'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'সম্পাদক'), findsOneWidget);
  });

  testWidgets(
    'import review names the kind of work and its fields in Bengali',
    (t) async {
      final imports = FakeImports()
        ..staging = const Staging(
          pending: 1,
          total: 1,
          batches: [
            StagedBatch(
              id: 1,
              source: 'kindle_clippings',
              filename: 'My Clippings.txt',
              works: 1,
              quotes: 1,
            ),
          ],
          works: [
            StagedWork(
              id: 4,
              batchId: 1,
              kind: 'book',
              title: 'Walden',
              author: 'Thoreau',
              year: 1854,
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
              text: 'Simplify.',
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
      await open(t, StagingScreen(service: imports, onApproved: () async {}));
      expect(find.text('নতুন বই হিসেবে যোগ হবে'), findsOneWidget);

      await t.tap(find.byType(Checkbox).last);
      await t.pumpAndSettle();
      await t.tap(find.text('ঘর সম্পাদনা করুন'));
      await t.pumpAndSettle();
      for (final label in ['অধ্যায়', 'লোকেশন', 'বক্তা', 'অভিনেতা', 'সময়']) {
        expect(find.widgetWithText(TextField, label), findsOneWidget);
      }
      expect(find.text('Chapter'), findsNothing);
    },
  );

  testWidgets('a finished job\'s counts are words, not the server\'s keys', (
    t,
  ) async {
    final admin = FakeAdmin()
      ..past = [
        const JobInfo(
          id: 9,
          kind: 'import',
          state: 'succeeded',
          counts: {'added': 300, 'skipped': 40},
        ),
      ];
    await open(t, AdminJobsScreen(service: admin));
    await t.tap(find.byType(Tab).at(1));
    await t.pumpAndSettle();
    expect(find.text('300টা যোগ হয়েছে'), findsOneWidget);
    expect(find.text('40টা বাদ'), findsOneWidget);
  });

  testWidgets('what a metadata source supplies is said in Bengali', (t) async {
    await open(t, AdminSourcesScreen(service: FakeAdmin()));
    expect(find.textContaining('সিনেমায়'), findsWidgets);
    expect(find.textContaining('বইয়ে'), findsWidgets);
    expect(find.textContaining('films'), findsNothing);
    expect(find.textContaining('books'), findsNothing);
  });

  testWidgets(
    'what the web says: an empty field starts ticked in Bengali too',
    (t) async {
      await open(
        t,
        ReverifyReviewScreen(
          service: FakeMetadata(),
          items: const [
            ReverifyItem(
              type: 'book',
              id: 1,
              title: 'Walden',
              status: 'changed',
              diffs: [
                FieldDiff(
                  field: 'description',
                  stored: '',
                  fresh: 'A book about a pond.',
                  source: 'openlibrary',
                ),
              ],
            ),
          ],
        ),
      );
      expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    },
  );

  testWidgets('statistics write decades in Bengali and count উদ্ধৃতি', (
    t,
  ) async {
    await open(t, StatsScreen(tools: _Tools(), picker: _Picker()));
    expect(find.text('1850-র দশক'), findsOneWidget);
    expect(find.text('উদ্ধৃতি'), findsWidgets);
    expect(find.text('উক্তি'), findsNothing);
  });

  for (final (group, heading) in [
    ('library.group.decade.label', '1850-র দশক'),
    ('common.field.language.label', 'বাংলা'),
  ]) {
    testWidgets('works grouped under $heading have a Bengali heading', (
      t,
    ) async {
      final (lib, _) = await _library();
      await open(
        t,
        LibraryScreen(
          store: lib,
          picker: _Picker(),
          section: LibrarySection.books,
        ),
      );
      await t.tap(find.byKey(const ValueKey('works-group')));
      await t.pumpAndSettle();
      await t.tap(find.text(Tr.current!.tr(group)).last);
      await t.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
    });
  }

  testWidgets(
    'a work page says উদ্ধৃতি, and heads a month\'s quotes in Bengali',
    (t) async {
      final (lib, book) = await _library();
      await open(
        t,
        Scaffold(
          body: WorkScreen(store: lib, workId: book.id, picker: _Picker()),
        ),
      );
      expect(find.text('উদ্ধৃতি যোগ করুন'), findsWidgets);
      expect(find.textContaining('উক্তি'), findsNothing);

      await t.ensureVisible(find.byKey(const ValueKey('work-group-chip')));
      await t.tap(find.byKey(const ValueKey('work-group-chip')));
      await t.pumpAndSettle();
      await t.tap(find.text('যে মাসে লেখা').last);
      await t.pumpAndSettle();
      expect(find.textContaining('ডিসেম্বর 2026'), findsWidgets);
      expect(find.textContaining('December'), findsNothing);
    },
  );

  testWidgets('deleting a quote from a work asks about an উদ্ধৃতি', (t) async {
    final (lib, book) = await _library();
    final quote = (await lib.quotes(workId: book.id)).single;
    await open(t, QuoteFormScreen(store: lib, workId: book.id, quote: quote));
    await t.ensureVisible(find.byIcon(Ti.trash));
    await t.tap(find.byIcon(Ti.trash));
    await t.pumpAndSettle();
    expect(find.text('এই উদ্ধৃতিটা মুছবেন?'), findsOneWidget);
  });

  testWidgets(
    'a quote on its own stays an উক্তি, on its board and on leaving',
    (t) async {
      final lib = MemoryLibrary();
      final board = await lib.addBoard('প্রবাদ');
      await lib.addQuote(
        QuoteDraft(text: 'Haste makes waste.', boardId: board.id),
      );
      await open(t, BoardScreen(store: lib, boardId: board.id));
      expect(find.text('1টা উক্তি'), findsOneWidget);

      final empty = await lib.addBoard('ভাষণ');
      await open(
        t,
        BoardScreen(key: UniqueKey(), store: lib, boardId: empty.id),
      );
      expect(find.text('উক্তি যোগ করুন'), findsOneWidget);

      final quote = (await lib.quotes()).single;
      await open(t, QuoteFormScreen(store: lib, quote: quote));
      await t.ensureVisible(find.byIcon(Ti.trash));
      await t.tap(find.byIcon(Ti.trash));
      await t.pumpAndSettle();
      expect(find.text('এই উক্তিটা মুছবেন?'), findsOneWidget);
    },
  );

  testWidgets('a stray mark says which field it is in, in Bengali', (t) async {
    final checks = FakeChecks()
      ..scan = const CleanupScan(
        rules: ['invisible'],
        items: [
          CleanupItem(
            kind: 'utterance',
            id: 1,
            workId: 0,
            workTitle: '',
            findings: [
              CleanupFinding(
                rule: 'invisible',
                field: 'quote',
                snippet: 'the «» word',
                afterSnippet: 'the word',
                count: 1,
                hash: 'h',
                ignored: false,
              ),
            ],
          ),
        ],
        open: 1,
        ignored: 0,
        truncated: false,
      );
    await open(t, ChecksScreen(checks: checks));
    await t.tap(find.text('বাড়তি চিহ্ন'));
    await t.pumpAndSettle();
    expect(find.textContaining('· উদ্ধৃতি'), findsOneWidget);
    expect(find.textContaining('Quote'), findsNothing);
  });
  testWidgets('the source keys are named in the language chosen, after being '
      'shown in English first', (t) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(home: AdminSourcesScreen(service: FakeAdmin())),
    );
    await t.pumpAndSettle();
    expect(find.text('Google Books key'), findsOneWidget);
    await t.pumpWidget(const SizedBox());

    await open(t, AdminSourcesScreen(service: FakeAdmin()));
    for (final english in [
      'Google Books key',
      'Amazon cookie',
      'Amazon domain',
    ]) {
      expect(find.text(english), findsNothing);
    }
  });
}
