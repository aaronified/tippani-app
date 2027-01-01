import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/account/prefs_effects.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/anthologies_screen.dart';
import 'package:tippani/screens/board_screen.dart';
import 'package:tippani/screens/boards_screen.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/screens/tags_screen.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/fake_anthologies.dart';
import '../support/fake_checks.dart';
import '../support/memory_library.dart';

// What a reader sees and does on a board, the tags pages and an anthology (issue 324).

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

/// The server's tags, only listed here.
class _Tags implements TagService {
  _Tags(this.rows);
  final List<ServerTag> rows;

  @override
  bool get available => true;

  @override
  Future<List<ServerTag>> list() async => [...rows];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ServerTag _tag(int id, String name, String style) =>
    ServerTag(id: id, name: name, color: 'blue', style: style, quotes: 1);

final _scheme = ColorScheme.fromSeed(seedColor: Colors.brown);

Future<void> _show(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(_scheme), home: home));
  await t.pumpAndSettle();
}

void main() {
  group('a board', () {
    testWidgets(
      'with no quotes offers to add one, and the quote is filed on it',
      (t) async {
        final lib = MemoryLibrary();
        final board = await lib.addBoard('Kitchen');
        await _show(t, BoardScreen(store: lib, boardId: board.id));
        // nothing to sort or group, and the count does not repeat the words under it
        expect(find.byTooltip('Sort'), findsNothing);
        expect(find.byTooltip('Group'), findsNothing);
        expect(find.text('0 quotes'), findsNothing);

        await t.tap(find.text('Add a quote'));
        await t.pumpAndSettle();
        await t.enterText(
          find.widgetWithText(TextField, 'The words'),
          'Salt last.',
        );
        await t.pump();
        await t.tap(find.byTooltip('Save'));
        await t.pumpAndSettle();

        expect(find.text('Salt last.'), findsOneWidget);
        expect(find.text('1 quote'), findsOneWidget);
        expect((await lib.quotes()).single.boardId, board.id);
      },
    );

    testWidgets(
      'its Sort menu opens under the bar, the chosen order on a tint',
      (t) async {
        final lib = MemoryLibrary();
        final board = await lib.addBoard('Kitchen');
        await lib.addQuote(QuoteDraft(text: 'Salt last.', boardId: board.id));
        await _show(t, BoardScreen(store: lib, boardId: board.id));

        await t.tap(find.byTooltip('Sort'));
        await t.pumpAndSettle();
        final chosen = find.text('Newest first');
        expect(
          t.getRect(chosen).top,
          greaterThanOrEqualTo(t.getRect(find.text('Kitchen')).bottom),
          reason: 'the board\'s name stays in sight',
        );
        expect(
          find.ancestor(of: chosen, matching: find.byType(DecoratedBox)).first,
          paints..rrect(color: _scheme.secondaryContainer),
        );
      },
    );

    testWidgets('groups under the glyph the shelves group by', (t) async {
      final lib = MemoryLibrary();
      final board = await lib.addBoard('Kitchen');
      await lib.addQuote(QuoteDraft(text: 'Salt last.', boardId: board.id));
      await _show(t, BoardScreen(store: lib, boardId: board.id));
      expect(
        find.descendant(
          of: find.byTooltip('Group'),
          matching: find.byIcon(Ti.layoutRows),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a new one picks its colour from round swatches', (t) async {
      final lib = MemoryLibrary();
      await _show(t, BoardsScreen(store: lib, picker: _Picker()));
      await t.tap(find.byTooltip('New board'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Name'), 'Kitchen');

      final yellow = find.byTooltip('Default');
      final size = t.getSize(yellow);
      expect(size.width, size.height, reason: 'a swatch, not a wide pill');
      expect(
        find.descendant(of: yellow, matching: find.byIcon(Ti.check)),
        findsNothing,
      );
      await t.tap(yellow);
      await t.pumpAndSettle();
      expect(
        find.descendant(of: yellow, matching: find.byIcon(Ti.check)),
        findsOneWidget,
      );
      // the dot keeps its own colour under the tick
      expect(
        find.descendant(of: yellow, matching: find.byType(DecoratedBox)).last,
        paints..circle(color: const Color(0xFFE5C34A)),
      );
      await t.tap(find.byTooltip('Save'));
      await t.pumpAndSettle();
      expect((await lib.boards()).single.color, 'yellow');
    });
  });

  testWidgets('a swatch is called by the name the reader gave the colour', (
    t,
  ) async {
    PrefsEffects.apply(ServerPrefs({'catName2': 'Doubt'}));
    addTearDown(() => PrefsEffects.apply(ServerPrefs.empty));
    await _show(t, BoardsScreen(store: MemoryLibrary(), picker: _Picker()));
    await t.tap(find.byTooltip('New board'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Doubt'), findsOneWidget);
    expect(find.bySemanticsLabel('Doubt'), findsOneWidget);
    for (final token in ['yellow', 'green', 'blue', 'pink']) {
      expect(find.byTooltip(token), findsNothing);
    }
  });

  testWidgets('a quote waiting to be imported picks its colour the same way', (
    t,
  ) async {
    final imports = FakeImports()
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
    await _show(t, StagingScreen(service: imports));
    await t.tap(find.text('Simplify, simplify.'));
    await t.pumpAndSettle();

    final chosen = find.byTooltip('Default');
    final size = t.getSize(chosen);
    expect(size.width, size.height, reason: 'a swatch, not a wide pill');
    expect(
      find.descendant(of: chosen, matching: find.byIcon(Ti.check)),
      findsOneWidget,
    );
  });

  group('tags', () {
    Future<void> open(WidgetTester t, List<ServerTag> server) async {
      final lib = MemoryLibrary();
      await lib.addQuote(
        const QuoteDraft(text: 'One', tags: ['sea', 'weather', 'zeal']),
      );
      await _show(
        t,
        TagsScreen(store: lib, picker: _Picker(), service: _Tags(server)),
      );
    }

    testWidgets('a row draws its style as a mark, not as a word', (t) async {
      final handle = t.ensureSemantics();
      await open(t, [_tag(1, 'sea', 'banner'), _tag(2, 'weather', 'tape')]);
      expect(find.textContaining('banner'), findsNothing);
      expect(find.textContaining('tape'), findsNothing);
      // a screen reader is still told the style
      expect(find.bySemanticsLabel(RegExp('banner')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('tape')), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      'a tag\'s page names the tag, counts its quotes and shows the tag first',
      (t) async {
        await open(t, []);
        await t.tap(find.text('#zeal'));
        await t.pumpAndSettle();
        expect(find.text('#zeal · 1 quote'), findsOneWidget);
        expect(
          t.getRect(find.text('#zeal')).left,
          lessThan(t.getRect(find.text('#sea')).left),
        );
      },
    );
  });

  group('an anthology with no poster', () {
    Future<void> open(WidgetTester t, String title) async {
      final service = FakeAnthologies();
      final a = service.seed(title);
      await _show(t, AnthologyScreen(service: service, id: a.id));
    }

    testWidgets('says its name once, in the bar', (t) async {
      await open(t, 'Openings');
      expect(find.text('Openings'), findsOneWidget);
    });

    testWidgets('prints a name the bar cuts short in full on the page', (
      t,
    ) async {
      final long = 'A very long winter of passages ' * 5;
      await open(t, long.trim());
      expect(find.text(long.trim()), findsNWidgets(2));
    });
  });
}
