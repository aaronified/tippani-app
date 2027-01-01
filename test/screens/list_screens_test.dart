import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/source_files_screen.dart';
import 'package:tippani/screens/tags_screen.dart';
import 'package:tippani/screens/tools_screens.dart';
import 'package:tippani/sources/sources_service.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/fake_console.dart';
import '../support/fake_metadata.dart';
import '../support/fake_sources.dart';
import '../support/fake_tools.dart';
import '../support/memory_library.dart';
import '../support/text_ink.dart';

/// The lists of tags, people, deleted things, statistics, source files and details (#336): what a reader sees on a
/// phone.

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

class _Tags implements TagService {
  @override
  bool get available => true;

  @override
  Future<List<ServerTag>> list() async => const [
    ServerTag(
      id: 1,
      name: 'courage',
      color: 'yellow',
      style: 'sticker',
      quotes: 2,
    ),
  ];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The screen [home] on a phone [width] wide, in the app's own theme and face.
Future<void> _show(
  WidgetTester t,
  Widget home, {
  double width = 412,
  double height = 2400,
  double scale = 1,
  bool dark = false,
}) async {
  await t.runAsync(() async {
    // the test font draws every letter a full em wide, which no phone does
    final data = ByteData.sublistView(
      File('assets/fonts/Inter.ttf').readAsBytesSync(),
    );
    await (FontLoader(uiFont)..addFont(Future.value(data))).load();
  });
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final schemes = ThemeChoice().schemes(null, null);
  await t.pumpWidget(
    MaterialApp(theme: buildTheme(dark ? schemes.$2 : schemes.$1), home: home),
  );
  await t.pumpAndSettle();
}

/// The card a row stands on.
Rect _cardOf(WidgetTester t, Finder inRow) =>
    t.getRect(find.ancestor(of: inRow, matching: find.byType(Card)).first);

Future<SourceFilesScreen> _sourceFiles({
  List<AttachedSource> attached = const [],
  List<SourceMount> mounts = const [SourceMount('books', 'Books')],
  ScanState scan = const ScanState(),
  List<FoundFile> found = const [],
}) async {
  final library = MemoryLibrary();
  final walden = await library.addWork(const WorkDraft(title: 'Walden'));
  await library.setWorkServerId(walden.id, 11);
  return SourceFilesScreen(
    service: FakeSources()
      ..attachedList = attached
      ..mountList = mounts
      ..scanNow = scan
      ..foundList = List.of(found),
    library: library,
    picker: FakeSourcePicker(),
  );
}

const _elsewhere = AttachedSource(
  id: 2,
  subject: 'screen',
  workId: 92,
  name: 'The.General.1926.srt',
  format: 'srt',
  bytes: 2000,
  origin: 'upload',
  state: 'file',
);

const _found = FoundFile(
  token: 't1',
  rel: 'films/general.srt',
  format: 'srt',
  subject: 'screen',
  workId: 3,
  title: 'The General',
);

StatsScreen _stats() => StatsScreen(
  tools: FakeTools()
    ..statsToShow = LibraryStats.fromJson({
      'annotations': 12000,
      'first_saved': '2026-01-02',
      'colors': {'yellow': 900000},
      'busiest_month': {'month': '2026-12', 'count': 4321},
      'most_annotated': {'id': 1, 'title': 'Walden', 'count': 10000},
      'most_quoted': {
        'id': 2,
        'title':
            'The Long and Winding Chronicle of a Winter That Would Not End',
        'count': 3,
      },
      'favourite_person': {'id': 0, 'title': 'Thoreau', 'count': 1},
      'timeline': [
        {'year': -375, 'works': 1, 'quotes': 3},
        {'year': 8, 'works': 1, 'quotes': 0},
        {'year': 1999, 'works': 1, 'quotes': 2},
      ],
    }),
);

void main() {
  group('the search', () {
    testWidgets('of the tags is in the bar, and finds as it is typed', (
      t,
    ) async {
      await _show(
        t,
        TagsScreen(store: MemoryLibrary(), picker: _Picker(), service: _Tags()),
      );
      final search = find.descendant(
        of: find.byType(ShellAppBar),
        matching: find.byType(TextField),
      );
      expect(search, findsOneWidget);
      await t.enterText(search, 'zz');
      await t.pumpAndSettle();
      expect(find.text('#courage'), findsNothing);
    });

    testWidgets('has an edge that can be seen round it in the dark', (t) async {
      await _show(
        t,
        PeopleConsoleScreen(console: FakeConsole(), onFilter: (_) {}),
        dark: true,
      );
      final pill = t.widget<Material>(
        find
            .descendant(
              of: find.byType(SearchBar),
              matching: find.byType(Material),
            )
            .first,
      );
      final edge = (pill.shape! as StadiumBorder).side;
      expect(edge.style, BorderStyle.solid);
      expect(edge.color, isNot(pill.color));
    });
  });

  group('source files', () {
    testWidgets('a file of a work this phone lacks is headed by its own name, '
        'and no context is not counted', (t) async {
      await _show(t, await _sourceFiles(attached: const [_elsewhere]));
      final row = t.widget<ListTile>(find.byType(ListTile));
      expect((row.title! as Text).data, 'The.General.1926.srt');
      expect(
        find.textContaining('A work not on this phone'),
        findsOneWidget,
        reason: 'still said, under the name',
      );
      expect(find.textContaining('Context for'), findsNothing);
      expect(
        t.getCenter(find.byTooltip('More')).dy,
        closeTo(_cardOf(t, find.byTooltip('More')).center.dy, 1),
      );
    });

    for (final (width, scale) in [(360.0, 1.0), (360.0, 1.5), (412.0, 1.5)]) {
      testWidgets('every tab says all of its name, clear of the corners, '
          '${width.round()} wide at ${(scale * 100).round()}% text', (t) async {
        await _show(
          t,
          await _sourceFiles(attached: const [_elsewhere]),
          width: width,
          scale: scale,
        );
        for (final label in ['Attached (1)', 'Found', 'Add']) {
          final word = find.text(label);
          final drawn = t.renderObject<RenderBox>(word);
          expect(
            drawn.size.width,
            greaterThanOrEqualTo(
              drawn.getMaxIntrinsicWidth(double.infinity).floorToDouble(),
            ),
            reason: label,
          );
          final at = t.getRect(word);
          expect(at.left, greaterThanOrEqualTo(20), reason: label);
          expect(at.right, lessThanOrEqualTo(width - 20), reason: label);
        }
      });
    }

    testWidgets('what was found is counted and put in plain words, and the '
        'buttons stand as far from the edges as the words', (t) async {
      await _show(
        t,
        await _sourceFiles(
          scan: const ScanState(
            state: 'done',
            scanned: 123456,
            found: 1200,
            unclaimed: 4200,
          ),
          found: const [_found],
        ),
      );
      await t.tap(find.byType(Tab).at(1));
      await t.pumpAndSettle();
      expect(
        find.text('123,456 files read, 1,200 fit a work, 4,200 match no work.'),
        findsOneWidget,
      );
      expect(find.text('To check (1)'), findsOneWidget);
      expect(find.text('Reject all'), findsOneWidget);
      final title = find.text('The General');
      final card = _cardOf(t, title);
      final attach = t.getRect(find.widgetWithText(FilledButton, 'Attach'));
      expect(
        card.right - attach.right,
        closeTo(t.getRect(title).left - card.left, 1),
      );
      expect(card.bottom - attach.bottom, greaterThanOrEqualTo(8));
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('a folder is chosen from a filled box that says its name, at '
          '${(scale * 100).round()}% on a small phone', (t) async {
        await _show(
          t,
          await _sourceFiles(
            mounts: const [
              SourceMount('books', 'Books'),
              SourceMount('films', 'Films'),
            ],
          ),
          width: 360,
          scale: scale,
        );
        await t.tap(find.byType(Tab).at(1));
        await t.pumpAndSettle();
        final box = find.byType(InputDecorator);
        expect(box, findsOneWidget);
        expect(t.widget<InputDecorator>(box).decoration.filled, isNot(false));
        final name = find.descendant(of: box, matching: find.text('Books'));
        final drawn = t.renderObject<RenderBox>(name.first);
        expect(
          drawn.size.width,
          greaterThanOrEqualTo(
            drawn.getMaxIntrinsicWidth(double.infinity).floorToDouble(),
          ),
        );
      });
    }
  });

  group('the bin', () {
    FakeTools tools() =>
        FakeTools()..put(1, 'Walden', kind: 'book', children: 3);

    testWidgets('says "Empty bin" in words, and a row deletes for good only '
        'from its menu', (t) async {
      await _show(t, BinScreen(tools: tools()));
      expect(find.text('Empty bin'), findsOneWidget);
      expect(find.byTooltip('Restore'), findsOneWidget);
      expect(find.byTooltip('Delete for good'), findsNothing);
      expect(find.text('Delete for good'), findsNothing);
      await t.tap(find.byTooltip('More'));
      await t.pumpAndSettle();
      expect(find.text('Delete for good'), findsOneWidget);
    });

    testWidgets('keeps a figure with its noun on a narrow phone, and breaks '
        'inside no word', (t) async {
      for (final width in [320.0, 340.0, 360.0, 380.0, 412.0]) {
        await _show(t, BinScreen(tools: tools()), width: width, scale: 1.5);
        final words = find.textContaining('with 3');
        final lines = drawnLines(t, words);
        expect(
          lines.any((l) => l.contains('3\u00A0quotes')),
          isTrue,
          reason: 'at $width: $lines',
        );
        // where the date has a line to itself it stays whole
        if (width >= 360) {
          expect(
            lines.any((l) => l.contains('6\u00A0November\u00A02026')),
            isTrue,
            reason: 'at $width: $lines',
          );
        }
        expect(brokenWords(t, words), isEmpty, reason: 'at $width');
      }
    });
  });

  testWidgets('a person is one "Author", and a figure stays with its noun', (
    t,
  ) async {
    final console = FakeConsole()
      ..peopleRows = const [
        PersonRecord(
          id: 1,
          name: 'Ursula K. Le Guin',
          kinds: ['author'],
          works: 12,
          quotes: 48,
          noPhoto: true,
        ),
      ];
    for (final width in [320.0, 340.0, 360.0, 380.0, 412.0]) {
      await _show(
        t,
        PeopleConsoleScreen(console: console, onFilter: (_) {}),
        width: width,
        scale: 1.5,
      );
      final lines = drawnLines(t, find.textContaining('48'));
      expect(
        find.textContaining(RegExp(r'^Author\W')),
        findsOneWidget,
        reason: 'the row says what one person is',
      );
      expect(
        lines.where((l) => RegExp(r'\d\s*$').hasMatch(l)),
        isEmpty,
        reason: 'at $width: $lines',
      );
    }
  });

  testWidgets('details: a short row holds its picture and its web glyph in the '
      'middle, and the filters are written as sentences', (t) async {
    final service = FakeMetadata()
      ..worksList = const [
        GapWork(kind: 'book', id: 1, title: 'Emma', gaps: ['Author']),
      ];
    await _show(t, MetadataToolsScreen(service: service, admin: true));
    expect(find.text('No author (1)'), findsOneWidget);
    final card = _cardOf(t, find.text('Emma'));
    final row = find.ancestor(
      of: find.text('Emma'),
      matching: find.byType(ListTile),
    );
    for (final glyph
        in find.descendant(of: row, matching: find.byType(Icon)).evaluate()) {
      expect(
        t.getCenter(find.byWidget(glyph.widget)).dy,
        closeTo(card.center.dy, 1),
      );
    }
  });

  group('statistics', () {
    testWidgets('a year with nothing quoted draws no bar, and years before the '
        'common era are said so', (t) async {
      await _show(t, _stats());
      expect(find.text('370s BCE'), findsOneWidget);
      expect(find.text('1–9'), findsOneWidget);
      // the figure stands straight on the year: there is nothing between them
      final none = t.getRect(find.text('0').last);
      final year = t.getRect(find.text('1–9'));
      expect(year.top - none.bottom, lessThanOrEqualTo(8));
    });

    testWidgets('the years stand across the width of their card', (t) async {
      await _show(t, _stats());
      final card = _cardOf(t, find.text('1990s'));
      expect(
        t.getCenter(find.text('370s BCE')).dx,
        lessThan(card.left + card.width / 3),
      );
      expect(
        t.getCenter(find.text('1990s')).dx,
        greaterThan(card.right - card.width / 3),
      );
    });

    testWidgets('figures, months, days and colours are written for a reader', (
      t,
    ) async {
      await _show(t, _stats());
      expect(find.text('900,000'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('10,000 quotes'), findsOneWidget);
      expect(find.text('4,321 saved'), findsOneWidget);
      expect(find.text('1 favourite'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('December 2026 (4,321)'), findsOneWidget);
      expect(find.text('2 January 2026'), findsOneWidget);
    });

    testWidgets('highlights that stand in pairs are one height', (t) async {
      await _show(t, _stats());
      double height(String label) => t
          .getSize(
            find
                .ancestor(of: find.text(label), matching: find.byType(Material))
                .first,
          )
          .height;
      final first = height('Most annotated');
      // the long title makes the first pair taller than the second would be on its own
      expect(height('Most quoted work'), first);
      expect(height('Most favourited person'), first);
      expect(height('Busiest month'), first);
    });
  });
}
