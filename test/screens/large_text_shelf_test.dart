import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/dictionary/dictionary_service.dart';
import 'package:tippani/dictionary/lookup_sheet.dart';
import 'package:tippani/dictionary/pack_downloads.dart';
import 'package:tippani/dictionary/saved_words.dart';
import 'package:tippani/dictionary/wiki_lookup.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/library/work_rating.dart';
import 'package:tippani/screens/admin_backup_screen.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/quote_menu.dart';
import 'package:tippani/screens/shelf_card.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/screens/works_view.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/widgets/fitting_segments.dart';
import 'package:tippani/widgets/token_search.dart';

import '../support/fake_console.dart';
import '../support/memory_library.dart';
import '../support/text_ink.dart';
import '../support/work_page_rig.dart' show NoPicker;

// LARGE TEXT on a small phone (issue #346): the app's own theme and face, a phone's width and the reader's text made
// large. What is checked is what a reader sees: a name is whole, and no word is broken in two.

int _n = 0;

Work _w(String title, {String creator = '', String series = ''}) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: creator,
  year: null,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(series: series, audioStatus: 'reading'),
);

/// Those of [words] drawn somewhere in less room than they need, so that their end is not seen.
List<String> _clipped(WidgetTester t, List<String> words) {
  final out = <String>[];
  for (final word in words) {
    final drawn = find.text(word);
    expect(drawn, findsWidgets);
    for (var i = 0; i < drawn.evaluate().length; i++) {
      final p = t.renderObject<RenderParagraph>(drawn.at(i));
      if (p.size.width < p.getMaxIntrinsicWidth(double.infinity) - 0.5) {
        out.add(word);
      }
    }
  }
  return out;
}

const _title = 'The Old Man and the Sea and the Town Beyond the Bay';
const _maker = 'Ernest Miller Hemingway of Oak Park';

/// Every piece of text under [f] that was cut short, with an ellipsis or without.
List<String> _cut(WidgetTester t, Finder f) {
  final out = <String>[];
  void walk(RenderObject o) {
    if (o is RenderParagraph && o.didExceedMaxLines) {
      out.add(o.text.toPlainText());
    }
    o.visitChildren(walk);
  }

  walk(t.renderObject(f));
  return out;
}

/// [home] in the app's own theme and face, on a phone 360 wide, with text [scale] times the usual.
Future<void> _show(WidgetTester t, Widget home, {double scale = 2}) async {
  await t.runAsync(() async {
    // the test font draws every letter a full em wide, which no phone does
    final data = ByteData.sublistView(
      File('assets/fonts/Inter.ttf').readAsBytesSync(),
    );
    await (FontLoader(uiFont)..addFont(Future.value(data))).load();
  });
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(360, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(ThemeChoice().schemes(null, null).$1),
      home: home,
    ),
  );
  await t.pumpAndSettle();
}

Widget _shelf(List<Work> works) => Scaffold(
  body: WorksView(works: works, onOpen: (_) {}, sectionKey: 'books'),
);

/// A looked-up word, as the reader's sheet shows it.
Future<void> _lookUp(WidgetTester t, {double scale = 2}) async {
  final folder = Directory.systemTemp.createTempSync('tippani_lookup');
  addTearDown(() => folder.deleteSync(recursive: true));
  await _show(
    t,
    Scaffold(
      body: DictionarySheet(
        word: 'harbour',
        language: 'en',
        service: DictionaryService(
          downloads: PackDownloads(folder: () async => folder),
        ),
        saved: SavedWords(
          remote: () => null,
          file: () async => File('${folder.path}/words.json'),
        ),
        wiki: WikiLookup(() => null),
      ),
    ),
    scale: scale,
  );
}

void main() {
  testWidgets('a shelf card at 200% says its title, its maker and its tag '
      'whole', (t) async {
    await _show(t, _shelf([_w(_title, creator: _maker)]));
    final card = find.byType(WorkTile);
    expect(_cut(t, card), isEmpty);
    expect(brokenWords(t, card), isEmpty);
    expect(linesOf(t, paragraphWith('No quotes yet')), hasLength(1));
  });

  testWidgets('at normal text the card keeps the words beside the cover and '
      'says the title whole', (t) async {
    final title = '$_title $_title';
    await _show(t, _shelf([_w(title, creator: _maker)]), scale: 1);
    final card = find.byType(WorkTile);
    final cover = find.descendant(
      of: card,
      matching: find.byType(MonogramCover),
    );
    expect(
      t.getRect(find.text(title)).left,
      greaterThan(t.getRect(cover).right),
    );
    expect(_cut(t, card), isNot(contains(title)));
  });

  testWidgets('at normal text the wall of covers and a pile of a series say '
      'their titles whole', (t) async {
    const series = 'The Long and Winding Tales of the Town Beyond the Bay';
    final title = '$_title $_title';
    await _show(
      t,
      _shelf([
        _w(title, creator: _maker),
        _w('One', creator: _maker, series: series),
        _w('Two', creator: _maker, series: series),
      ]),
      scale: 1,
    );
    final wall = find.byType(WorksView);
    await t.tap(find.byTooltip('Stack series'));
    await t.pumpAndSettle();
    // the maker's line under a title is still one line at normal size, so only the titles are asked about
    void whole() {
      expect(find.text(title), findsOneWidget);
      expect(find.text(series), findsOneWidget);
      expect(_cut(t, wall), isNot(contains(title)));
      expect(_cut(t, wall), isNot(contains(series)));
    }

    whole();
    await t.tap(find.byTooltip('Show as covers'));
    await t.pumpAndSettle();
    whole();
  });

  testWidgets('the wall of covers at 200% says each title whole', (t) async {
    await _show(
      t,
      _shelf([_w(_title, creator: _maker), _w('Walden', creator: 'Thoreau')]),
    );
    await t.tap(find.byTooltip('Show as covers'));
    await t.pumpAndSettle();
    final wall = find.byType(WorksView);
    expect(_cut(t, wall), isEmpty);
    expect(brokenWords(t, find.text(_title)), isEmpty);
    // still a wall: two covers side by side
    expect(
      t.getTopLeft(find.text('Walden')).dy,
      t.getTopLeft(find.text(_title)).dy,
    );
  });

  testWidgets('a pile of a series at 200% says its name whole, as a row and '
      'as a cover', (t) async {
    const series = 'The Long and Winding Tales of the Town Beyond the Bay';
    await _show(
      t,
      _shelf([
        _w('One', creator: _maker, series: series),
        _w('Two', creator: _maker, series: series),
      ]),
    );
    await t.tap(find.byTooltip('Stack series'));
    await t.pumpAndSettle();
    expect(_cut(t, find.byType(WorksView)), isEmpty);
    expect(brokenWords(t, find.text(series)), isEmpty);
    await t.tap(find.byTooltip('Show as covers'));
    await t.pumpAndSettle();
    expect(_cut(t, find.byType(WorksView)), isEmpty);
    expect(brokenWords(t, find.text(series)), isEmpty);
  });

  testWidgets('a quote card at 200% says its book\'s title whole', (t) async {
    final quote = Quote(
      id: 1,
      workId: 1,
      text: 'Simplify.',
      translation: '',
      language: '',
      speaker: '',
      chapter: '',
      location: '',
      note: '',
      color: 'yellow',
      favorite: false,
      notedAt: DateTime.utc(2026),
      source: 'manual',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      tags: const [],
    );
    await _show(
      t,
      Scaffold(
        body: QuoteTile(
          quote: quote,
          work: _w(_title, creator: _maker),
          onTap: () {},
          onFavourite: () {},
          menu: QuoteMenu(
            store: MemoryLibrary(),
            quote: quote,
            picker: NoPicker(),
            onChanged: () {},
          ),
        ),
      ),
    );
    final title = paragraphWith('The Old Man');
    expect(said(t, title), _title);
    expect(_cut(t, title), isEmpty);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('the filters\' rating choice at ${(scale * 100).round()}% text '
        'keeps its words whole, and the last is reached', (t) async {
      final chosen = <WorkFilters>[];
      await _show(
        t,
        Scaffold(
          body: WorkFilterSheet(
            works: [_w('A')],
            sets: WorkFormSets.none,
            initial: WorkFilters.none,
            catalogue: false,
            onChanged: chosen.add,
          ),
        ),
        scale: scale,
      );
      expect(brokenWords(t, find.byType(WorkFilterSheet)), isEmpty);
      expect(_clipped(t, ['Any', 'Book', 'Audio', 'Sites']), isEmpty);
      await t.ensureVisible(find.text('Sites'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sites'));
      await t.pumpAndSettle();
      expect(chosen.last.ratingScope, RatingScope.community);
    });
  }

  testWidgets('the Book and Audiobook switch at 200% keeps its words whole', (
    t,
  ) async {
    await _show(
      t,
      Scaffold(
        body: ShelfCard(
          work: _w('A'),
          store: MemoryLibrary(),
          onChanged: () {},
          hasAudio: true,
        ),
      ),
    );
    for (final word in ['Book', 'Audiobook']) {
      expect(brokenWords(t, find.text(word)), isEmpty);
    }
    expect(_clipped(t, ['Book', 'Audiobook']), isEmpty);
    await t.tap(find.text('Book'));
    await t.pumpAndSettle();
    expect(find.text('Status'), findsOneWidget);
  });

  testWidgets('the tabs of a looked-up word at 200% keep their words whole', (
    t,
  ) async {
    await _lookUp(t);
    for (final word in ['Dictionary', 'Wikipedia', 'Fandom']) {
      expect(brokenWords(t, find.text(word)), isEmpty);
    }
    expect(_clipped(t, ['Dictionary', 'Wikipedia', 'Fandom']), isEmpty);
  });

  testWidgets('at normal text the chosen tab of a looked-up word keeps its '
      'word whole beside the others', (t) async {
    await _lookUp(t, scale: 1);
    for (final word in ['Dictionary', 'Wikipedia', 'Fandom']) {
      expect(brokenWords(t, find.text(word)), isEmpty);
    }
    expect(_clipped(t, ['Dictionary', 'Wikipedia', 'Fandom']), isEmpty);
  });

  testWidgets('the backup dialog at 200% keeps Password and Passphrase whole, '
      'and either can be chosen', (t) async {
    await _show(
      t,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                askBackupSecret(context, title: 'Back up', body: 'Choose.'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    for (final word in ['Password', 'Passphrase']) {
      expect(brokenWords(t, find.text(word)), isEmpty);
    }
    expect(_clipped(t, ['Password', 'Passphrase']), isEmpty);
    await t.ensureVisible(find.text('Passphrase'));
    await t.pumpAndSettle();
    await t.tap(find.text('Passphrase'));
    await t.pumpAndSettle();
    expect(find.text('Your password'), findsNothing);
  });

  testWidgets('a label on two lines stays inside the button\'s outline', (
    t,
  ) async {
    await _show(
      t,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 240,
            child: FittingSegments<String>(
              values: const ['Page location', 'Book'],
              label: (v) => v,
              selected: 'Book',
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    final label = find.text('Page location');
    expect(linesOf(t, label).length, greaterThan(1));
    // the outline the button draws: its own shape, or Material's round ends
    final button = find.byType(SegmentedButton<String>);
    final shape =
        t.widget<SegmentedButton<String>>(button).style?.shape?.resolve({}) ??
        const StadiumBorder();
    final outline = shape.getOuterPath(
      t.getRect(button).deflate(4),
      textDirection: TextDirection.ltr,
    );
    for (final line in linesOf(t, label)) {
      final below = line.center.dy + line.height / 4;
      expect(outline.contains(Offset(line.left + 1, below)), isTrue);
    }
  });

  testWidgets('a search box at 200% says its whole hint', (t) async {
    const hint = 'Search words, names, tags and titles';
    await _show(
      t,
      Scaffold(
        body: TokenSearchField(
          controller: TextEditingController(),
          hintText: hint,
          sources: () => const SearchSources(),
        ),
      ),
    );
    expect(_cut(t, find.byType(TokenSearchField)), isEmpty);
    expect(linesOf(t, find.text(hint)).length, greaterThan(1));
  });

  testWidgets('the search in the bar of People and characters at 200% says '
      'its whole hint', (t) async {
    await _show(
      t,
      PeopleConsoleScreen(console: FakeConsole(), onFilter: (_) {}),
    );
    final hint = find.text('Search names and spellings');
    expect(_cut(t, find.byType(SearchBar)), isEmpty);
    // inside the pill, and above the tabs
    expect(
      t.getRect(hint).bottom,
      lessThan(t.getRect(find.byType(TabBar)).top),
    );
  });
}
