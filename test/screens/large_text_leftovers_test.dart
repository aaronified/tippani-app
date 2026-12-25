import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/checks/checks_service.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/screens/tags_screen.dart';
import 'package:tippani/share/share_subject.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/quote_context.dart';
import 'package:tippani/widgets/problem_note.dart';

import '../support/fake_checks.dart';
import '../support/memory_library.dart';

// Layout and wording left over on the tag sheet, pending imports, the share screen, Where this is, a person's page and
// Corrections (issues 374, 376, 378 and 420).

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

const _longName =
    'a very long tag name about solitude, the sea, and everything left unsaid';

class _Tags implements TagService {
  final saved = <String>[];

  @override
  bool get available => true;

  @override
  Future<List<ServerTag>> list() async => [
    const ServerTag(
      id: 1,
      name: _longName,
      color: 'blue',
      style: '',
      quotes: 1,
    ),
  ];

  @override
  Future<ServerTag> save(
    ServerTag tag, {
    String? name,
    String? color,
    String? style,
  }) async {
    saved.add('$color');
    return tag;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Lines implements QuoteContextSource {
  _Lines({this.fail = false});

  bool fail;

  @override
  Future<QuoteContext?> fetch(
    Quote quote,
    Work? work, {
    int? before,
    int? after,
  }) async {
    if (fail) throw const ServerException('The server said no.');
    return QuoteContext(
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
}

class _People implements PeopleService {
  @override
  bool get available => true;

  @override
  Future<PersonDetail?> person(int id) async => const PersonDetail(
    id: 3,
    name: 'Herman Melville',
    quotes: 5,
    sharedLines: 2,
    lines: [LineOf(id: 1, text: 'Call me Ishmael.')],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _words = 'Simplify, simplify.';

Future<void> _show(
  WidgetTester t,
  Widget home, {
  Size size = const Size(360, 640),
  double scale = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown)),
      home: home,
    ),
  );
  await t.pumpAndSettle();
}

/// Whether what [finder] shows stands on one line, and none of it was cut.
void _expectOneLine(WidgetTester t, Finder finder) {
  final p = t.renderObject<RenderParagraph>(
    find.descendant(of: finder, matching: find.byType(RichText)),
  );
  expect(p.didExceedMaxLines, isFalse);
  expect(p.size.height, p.getMaxIntrinsicHeight(double.infinity));
  expect(p.size.width, p.getMaxIntrinsicWidth(double.infinity));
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
        text: _words,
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

Future<QuoteContextScreen> _context(_Lines source) async {
  final lib = MemoryLibrary();
  final w = await lib.addWork(const WorkDraft(title: 'Walden'));
  final q = await lib.addQuote(
    QuoteDraft(
      text: _words,
      workId: w.id,
      chapter: 'Chapter II',
      location: '22',
    ),
  );
  return QuoteContextScreen(quote: q, work: w);
}

void main() {
  testWidgets('a tag sheet taller than the screen still reaches Save', (
    t,
  ) async {
    final tags = _Tags();
    await _show(
      t,
      TagsScreen(store: MemoryLibrary(), picker: _Picker(), service: tags),
      scale: 2,
    );
    await t.tap(find.byIcon(Ti.dotsVertical));
    await t.pumpAndSettle();
    await t.tap(find.text('Colour and style'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Save').hitTestable(), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(tags.saved, ['blue']);
  });

  for (final (size, scale) in const [
    (Size(360, 640), 1.5),
    (Size(412, 915), 2.0),
  ]) {
    testWidgets('the selection bar breaks no word at $scale times the text', (
      t,
    ) async {
      final imports = _imports();
      await _show(
        t,
        StagingScreen(service: imports),
        size: size,
        scale: scale,
      );
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      _expectOneLine(t, find.text('1 selected'));
      await t.tap(find.text('Approve 1'));
      await t.pumpAndSettle();
      expect(imports.approved, hasLength(1));
    });
  }

  testWidgets('a pending quote with no words says why as other forms do', (
    t,
  ) async {
    await _show(
      t,
      StagingScreen(service: _imports()),
      size: const Size(412, 915),
    );
    await t.tap(find.text(_words));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, _words), '');
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.byType(ProblemNote), findsOneWidget);
  });

  testWidgets('Where this is says a failure as other screens do', (t) async {
    final source = _Lines(fail: true);
    await _show(t, ContextScope(source: source, child: await _context(source)));
    expect(
      find.widgetWithText(ProblemNote, 'The server said no.'),
      findsOneWidget,
    );
    source.fail = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.byType(ProblemNote), findsNothing);
    expect(find.text(_words), findsOneWidget);
  });

  testWidgets('at large text the chapter and page are whole, and open', (
    t,
  ) async {
    final source = _Lines();
    await _show(
      t,
      ContextScope(source: source, child: await _context(source)),
      size: const Size(412, 915),
      scale: 1.5,
    );
    final place = find.text('Chapter II · p. 22');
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

  testWidgets('at large text no share option\'s label is broken', (t) async {
    final lib = MemoryLibrary();
    final q = await lib.addQuote(const QuoteDraft(text: _words));
    await _show(
      t,
      ShareScreen(subject: QuoteShare(q, null), picker: _Picker()),
      size: const Size(412, 915),
      scale: 1.5,
    );
    for (final label in ['Look', 'Material']) {
      _expectOneLine(t, find.text(label));
    }
  });

  testWidgets('the line under a person\'s quotes names the button above', (
    t,
  ) async {
    await _show(
      t,
      PeopleServiceScope(
        service: _People(),
        child: Scaffold(
          body: PersonScreen(id: 3, name: 'Herman Melville', onFilter: (_) {}),
        ),
      ),
      size: const Size(412, 2000),
    );
    expect(find.text('Show 7 quotes'), findsOneWidget);
    final line = find.text('Showing 1 of 5. "Show 7 quotes" lists them all.');
    expect(line, findsOneWidget);
    // in line with the rest of the page
    expect(
      t.getTopLeft(line).dx,
      t.getTopLeft(find.widgetWithText(FilledButton, 'Show 7 quotes')).dx,
    );
  });

  testWidgets('accepting a bucket with one edited quote says "is"', (t) async {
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
            edited: true,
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
    );
    await t.ensureVisible(find.text('Corrections'));
    await t.pumpAndSettle();
    await t.tap(find.text('Corrections'));
    await t.pumpAndSettle();
    await t.tap(find.text('Accept all 1'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('1 you edited yourself is left alone.'),
      findsOneWidget,
    );
  });
}
