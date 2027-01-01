import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/quote_chips.dart';
import 'package:tippani/people/face_stack.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/work_details_section.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/screens/quote_chips_row.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/fake_server.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
const _melville = '0123456789abcdef.png';
const _ishmael = 'fedcba9876543210.png';

class _Rig {
  _Rig(this.server, this.directory, this.service, this.controller);
  final FakeServer server;
  final PairedPeopleDirectory directory;
  final PairedPeopleService service;
  final AppController controller;
}

Future<_Rig> _rig() async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  final controller = AppController(
    SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    clientFactory: server.factory,
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My phone');
  final dir = await Directory.systemTemp.createTemp('tippani_person');
  addTearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // a picture file may still be open on Windows
    }
  });

  server.people['author'] = [
    {'id': 3, 'name': 'Herman Melville', 'image_path': _melville},
  ];
  server.people['actor'] = [
    {'id': 9, 'name': 'Richard Basehart', 'image_path': ''},
  ];
  server.characterRows.add({
    'id': 7,
    'name': 'Ishmael',
    'image_path': _ishmael,
  });
  server.covers[_melville] = _png;
  server.covers[_ishmael] = _png;
  server.personDetails[3] = {
    'id': 3,
    'name': 'Herman Melville',
    'kinds': ['author'],
    'bio': 'Wrote Moby-Dick.',
    'born': '1819',
    'died': '1891',
    'links': 'https://en.wikipedia.org/wiki/Herman_Melville\nhttps://example.com/x | My site',
    'note': 'A favourite.',
    'image_path': _melville,
    'signature_path': '',
    'aliases': ['H. Melville'],
    'credits': [
      {
        'kind': 'book',
        'work_id': 1,
        'title': 'Moby-Dick',
        'role': 'author',
        'year': 1851,
      },
    ],
    'roles': [],
    'lines': [
      {
        'id': 1,
        'text': 'Call me Ishmael.',
        'name': 'Herman Melville',
        'work_id': 1,
        'work_title': 'Moby-Dick',
        'favorite': true,
      },
    ],
    'shared_lines': 2,
    'quotes': 5,
    'favourites': 1,
  };
  server.personDetails[9] = {
    'id': 9,
    'name': 'Richard Basehart',
    'kinds': ['actor'],
    'aliases': [],
    'credits': [],
    'roles': [],
    'lines': [],
  };
  server.characterDetails[7] = {
    'id': 7,
    'name': 'Ishmael',
    'description': 'The narrator.',
    'image_path': _ishmael,
    'aliases': ['Call-me-Ishmael'],
    'appearances': [
      {
        'kind': 'movie',
        'work_id': 2,
        'work_title': 'Moby Dick (1956)',
        'character': 'Ishmael',
        'actor': 'Richard Basehart',
        'image': '/covers/ishmael-in-moby-dick.jpg',
      },
    ],
    'lines': [],
    'quotes': 1,
    'favourites': 0,
  };

  final directory = PairedPeopleDirectory(
    controller,
    CoverCache(controller, folder: Directory('${dir.path}/covers')),
    folder: Directory('${dir.path}/people'),
  );
  await directory.ready();
  return _Rig(server, directory, PairedPeopleService(controller), controller);
}

/// The scopes wrap the navigator, as in the app, so a page pushed from [child] can reach them too.
Widget _scoped(_Rig r, Widget child, {bool console = true}) => MaterialApp(
  builder: (context, page) => PeopleDirectoryScope(
    directory: r.directory,
    child: PeopleServiceScope(
      service: r.service,
      child: PeopleConsoleScope(
        console: console ? PairedPeopleConsole(r.controller) : null,
        child: page!,
      ),
    ),
  ),
  home: Scaffold(body: child),
);

Quote _quote({String speaker = ''}) => Quote(
  id: 1,
  workId: 1,
  text: 'Call me Ishmael.',
  translation: '',
  language: '',
  speaker: speaker,
  chapter: '',
  location: '',
  note: '',
  color: '',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
);

Work _work(WorkKind kind, {String creator = ''}) => Work(
  id: 1,
  kind: kind,
  title: 'Moby-Dick',
  creator: creator,
  year: 1851,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

/// A tall screen, so a long page is built in full.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  // real file work (the pictures) happens outside the test clock
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

/// Settles until [what] is on screen: the server calls and the directory's disk copy run outside the test clock, and a
/// loaded machine takes longer than a fixed few turns.
Future<void> _until(WidgetTester tester, Finder what) async {
  for (var i = 0; i < 40 && what.evaluate().isEmpty; i++) {
    await _settle(tester);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('links', () {
    test('a provider is named, an unknown address gets its host, a given name wins', () {
      final l = parseLinks(
        'https://en.wikipedia.org/wiki/X\nhttps://www.example.com/a\nhttps://imdb.com/n | Their page\nnot a link',
      );
      expect(l.map((x) => x.label), ['Wikipedia', 'example.com', 'Their page']);
    });
  });

  group('the pills', () {
    test('a work page leaves out its own author, and keeps the speaker', () {
      final w = _work(WorkKind.book, creator: 'Herman Melville');
      final q = _quote(speaker: 'Ishmael');
      expect(chipsFor(q, w).map((c) => c.name), ['Herman Melville', 'Ishmael']);
      expect(chipsFor(q, w, omitAuthor: true).map((c) => c.name), ['Ishmael']);
    });

    test('a credit is split into the people in it', () {
      expect(creditNames('Neil Gaiman & Terry Pratchett'), [
        'Neil Gaiman',
        'Terry Pratchett',
      ]);
      expect(creditNames('A, B and A'), ['A', 'B']);
    });

    Future<void> openMelville(
      WidgetTester tester,
      void Function(Map<String, Object?> d) change,
    ) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      change(r.server.personDetails[3]!);
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(),
            work: _work(WorkKind.book, creator: 'Herman Melville'),
            onTap: (_) {},
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Herman Melville'));
      await tester.pumpAndSettle();
      await _settle(tester);
    }

    testWidgets('a person with no quotes is not offered a button that shows '
        'none', (tester) async {
      await openMelville(tester, (d) {
        d['quotes'] = 0;
        d['shared_lines'] = 0;
      });
      expect(find.text('Wrote Moby-Dick.'), findsOneWidget);
      expect(find.textContaining('Show 0'), findsNothing);
    });

    testWidgets('a person born before the common era is dated BCE, not with '
        'a minus sign', (tester) async {
      await openMelville(tester, (d) {
        d['born'] = '-428';
        d['died'] = '-348';
      });
      expect(find.text('428 BCE – 348 BCE'), findsOneWidget);
      // and the Born and Died rows under About say it the same way, not "-428"
      expect(find.text('428 BCE'), findsOneWidget);
      expect(find.text('348 BCE'), findsOneWidget);
      expect(find.text('-428'), findsNothing);
    });

    testWidgets('a person with little written has their empty details folded '
        'away, as a work has', (tester) async {
      await openMelville(tester, (d) {
        for (final k in ['bio', 'died', 'note', 'links']) {
          d[k] = '';
        }
        d['aliases'] = <String>[];
      });
      expect(find.text('Born'), findsOneWidget);
      expect(find.text('Died'), findsNothing);
      expect(find.text('Also written as'), findsNothing);
      // the one left is the Links section, which is not a row of the card
      expect(find.text('not said'), findsOneWidget);
      expect(
        find.text('Sort name, Died, About, Also written as, Your note'),
        findsOneWidget,
      );
      await tester.tap(find.text('Show empty fields'));
      await tester.pumpAndSettle();
      expect(find.text('Died'), findsOneWidget);
      expect(find.text('Also written as'), findsOneWidget);
      await tester.tap(find.text('Hide empty fields'));
      await tester.pumpAndSettle();
      expect(find.text('Died'), findsNothing);
    });

    testWidgets('a character\'s empty details are folded away too', (
      tester,
    ) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(r, CharacterScreen(id: 7, name: 'Ishmael', onFilter: (_) {})),
      );
      await _until(tester, find.text('Show empty fields'));
      expect(find.text('About'), findsOneWidget);
      expect(find.text('Born'), findsNothing);
      expect(find.text('not said'), findsNothing);
      expect(find.text('Sort name, Born, Your note'), findsOneWidget);
      await tester.tap(find.text('Show empty fields'));
      await tester.pumpAndSettle();
      expect(find.text('Born'), findsOneWidget);
    });

    testWidgets('at the largest text the name at the top grows no further '
        'than at 130%, while the line under it still grows', (tester) async {
      // the name at the top is the one printed straight over its years
      Size nameOverYears() {
        final years = tester.getRect(find.text('1819 – 1891'));
        final above = find
            .text('Herman Melville')
            .evaluate()
            .map((e) => tester.getRect(find.byWidget(e.widget)))
            .where((r) => r.bottom <= years.top + 1)
            .reduce((a, b) => a.bottom > b.bottom ? a : b);
        return above.size;
      }

      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      await openMelville(tester, (d) {});
      final name130 = nameOverYears();
      final years130 = tester.getSize(find.text('1819 – 1891'));
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      await tester.pumpAndSettle();
      expect(nameOverYears().height, name130.height);
      expect(
        tester.getSize(find.text('1819 – 1891')).height,
        greaterThan(years130.height),
      );
    });

    testWidgets('the name is printed at the head of the page only once the '
        'large one has scrolled away', (tester) async {
      tester.view.physicalSize = const Size(412, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(
          r,
          PersonScreen(id: 3, name: 'Herman Melville', onFilter: (_) {}),
        ),
      );
      await _until(tester, find.text('1819 – 1891'));
      final years = tester.getRect(find.text('1819 – 1891'));
      final close = tester.getRect(find.byTooltip('Close'));
      // how many times the name stands level with the close button, in the page's head
      int inTheHead() => find
          .text('Herman Melville')
          .hitTestable()
          .evaluate()
          .where(
            (e) => tester.getRect(find.byWidget(e.widget)).top < close.bottom,
          )
          .length;
      expect(inTheHead(), 0);
      expect(find.text('Person').hitTestable(), findsNothing);
      expect(find.text('Author'), findsOneWidget, reason: 'capitalised');
      expect(find.text('applies to every work'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(inTheHead(), 1);
      expect(find.text('Person').hitTestable(), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('1819 – 1891')), years);
      expect(inTheHead(), 0);

      // a window made tall enough for the whole page brings the large name back without a scroll
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Person').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(412, 3000);
      await tester.pumpAndSettle();
      expect(find.text('1819 – 1891'), findsOneWidget);
      expect(find.text('Person').hitTestable(), findsNothing);
    });

    testWidgets('the tools stand with their words in the middle and in the '
        'accent, and Reframe only where there is a portrait to move', (
      tester,
    ) async {
      await openMelville(tester, (d) {});
      await _until(tester, find.text('Reframe'));
      for (final words in ['Choose a portrait', 'Reframe']) {
        final pill = find.ancestor(
          of: find.text(words),
          matching: find.bySubtype<OutlinedButton>(),
        );
        final p = tester.getRect(pill), w = tester.getRect(find.text(words));
        expect(
          w.left - p.left,
          moreOrLessEquals(p.right - w.right),
          reason: words,
        );
        final drawn = tester.widget<RichText>(
          find.descendant(of: pill, matching: find.byType(RichText)),
        );
        expect(
          drawn.text.style!.color,
          Theme.of(tester.element(pill)).colorScheme.primary,
          reason: words,
        );
      }
    });

    testWidgets('a portrait the phone cannot draw is not offered to be '
        'reframed, only replaced or removed', (tester) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      const lost = '00000000000000bb.png';
      r.server.personDetails[3]!['image_path'] = lost;
      await tester.pumpWidget(
        _scoped(
          r,
          PersonScreen(id: 3, name: 'Herman Melville', onFilter: (_) {}),
        ),
      );
      await _until(tester, find.text('Choose a portrait'));
      for (var i = 0; i < 5; i++) {
        await _settle(tester);
      }
      expect(find.text('Remove the portrait'), findsOneWidget);
      expect(find.text('Reframe'), findsNothing);
    });

    testWidgets('a character\'s picture that cannot be drawn is not offered to '
        'be reframed either, and one that can is', (tester) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      Future<void> open(String picture) async {
        r.server.characterDetails[7]!['image_path'] = picture;
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _scoped(r, CharacterScreen(id: 7, name: 'Ishmael', onFilter: (_) {})),
        );
        await _until(tester, find.text('Choose a picture'));
        for (var i = 0; i < 5; i++) {
          await _settle(tester);
        }
      }

      await open(_ishmael);
      await _until(tester, find.text('Reframe'));
      expect(find.text('Reframe'), findsOneWidget);
      await open('00000000000000bb.png');
      expect(find.text('Choose a picture'), findsOneWidget);
      expect(find.text('Reframe'), findsNothing);
    });

    testWidgets('a long word in a work\'s title stays whole on the strip, and '
        'the pale block of All works sits in the middle of its tile', (
      tester,
    ) async {
      // long enough to run past the two lines, so the word stands where the closing mark goes
      const title = 'The Chronicles of everything that happened at sea';
      await openMelville(tester, (d) {
        (d['credits'] as List).first['title'] = title;
      });
      final drawn = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(title).first,
          matching: find.byType(RichText),
        ),
      );
      List<TextBox> letter(int i) => drawn.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      // "Chronicles" is letters 4 to 13: all drawn, and on one line
      expect(letter(13), isNotEmpty, reason: 'the word is not cut short');
      expect(
        {for (var i = 4; i <= 13; i++) letter(i).single.top},
        hasLength(1),
        reason: 'the word is not broken over two lines',
      );
      final tile = find.ancestor(
        of: find.text('All works'),
        matching: find.byType(InkWell),
      );
      final block = find
          .ancestor(of: find.byIcon(Ti.books), matching: find.byType(Container))
          .first;
      expect(
        tester.getCenter(block).dx,
        moreOrLessEquals(tester.getCenter(tile.first).dx),
      );
    });

    testWidgets(
      'a pill opens the person\'s page, and its button filters the library',
      (tester) async {
        _tall(tester);
        final r = (await tester.runAsync(_rig))!;
        ChipFilter? got;
        await tester.pumpWidget(
          _scoped(
            r,
            QuoteChipsRow(
              quote: _quote(),
              work: _work(WorkKind.book, creator: 'Herman Melville'),
              onTap: (f) => got = f,
            ),
          ),
        );
        await _settle(tester);
        await tester.tap(find.text('Herman Melville'));
        await tester.pumpAndSettle();
        await _settle(tester);

        // the page: bio, dates, the alias, the work, the line, the links
        expect(find.text('Wrote Moby-Dick.'), findsOneWidget);
        expect(find.text('1819 – 1891'), findsOneWidget);
        expect(find.text('H. Melville'), findsOneWidget);
        expect(find.text('Moby-Dick'), findsWidgets);
        expect(find.text('Call me Ishmael.'), findsOneWidget);
        expect(find.text('Wikipedia'), findsOneWidget);
        expect(find.text('My site'), findsOneWidget);
        expect(got, isNull, reason: 'opening the page does not filter');

        await tester.ensureVisible(find.text('Show 7 quotes'));
        await tester.tap(find.text('Show 7 quotes'));
        await tester.pumpAndSettle();
        expect(got!.name, 'Herman Melville');
        expect(
          find.text('Wrote Moby-Dick.'),
          findsNothing,
          reason: 'the page closed',
        );
      },
    );

    testWidgets(
      'the works strip starts on all works, and a work opens its quotes',
      (tester) async {
        _tall(tester);
        final r = (await tester.runAsync(_rig))!;
        ChipFilter? got;
        await tester.pumpWidget(
          _scoped(
            r,
            QuoteChipsRow(
              quote: _quote(),
              work: _work(WorkKind.book, creator: 'Herman Melville'),
              onTap: (f) => got = f,
            ),
          ),
        );
        await _settle(tester);
        await tester.tap(find.text('Herman Melville'));
        await tester.pumpAndSettle();
        await _settle(tester);
        expect(find.text('All works'), findsOneWidget);
        expect(find.text('1 in the library'), findsOneWidget);
        expect(
          find.text('Open Moby-Dick'),
          findsNothing,
          reason: 'every work is chosen',
        );
        await tester.tap(find.text('Author · 1851').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Moby-Dick'));
        await tester.pumpAndSettle();
        expect(got!.name, 'Moby-Dick');
      },
    );

    testWidgets('a name the server has no record of is said to be missing, and '
        'then offered a search of the quotes for it', (tester) async {
      final r = (await tester.runAsync(_rig))!;
      ChipFilter? got;
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(speaker: 'Nobody Known'),
            work: null,
            onTap: (f) => got = f,
          ),
        ),
      );
      await tester.tap(find.text('Nobody Known'));
      await tester.pumpAndSettle();
      final said = find.text('Nobody Known is not in your library yet.');
      final search = find.ancestor(
        of: find.text('Search your quotes for this name'),
        matching: find.bySubtype<FilledButton>(),
      );
      expect(said, findsOneWidget);
      // it promises a search, not quotes the page cannot know are there
      expect(find.text('Show their quotes'), findsNothing);
      expect(
        tester.getRect(said).bottom,
        lessThanOrEqualTo(tester.getRect(search).top),
        reason: 'the page says what is missing before what can be done',
      );
      expect(tester.getRect(said).left, tester.getRect(search).left);
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(got!.name, 'Nobody Known');
    });

    testWidgets('a name with no record can be added, and then has the tools', (
      tester,
    ) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(speaker: 'Nobody Known'),
            work: null,
            onTap: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('Nobody Known'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a portrait'), findsNothing);
      await tester.tap(find.text('Add Nobody Known to your library'));
      await _until(tester, find.text('Choose a portrait'));
      expect(
        find.text('Nobody Known is not in your library yet.'),
        findsNothing,
      );
      expect(find.text('Choose a portrait'), findsOneWidget);
      final sent = r.server.personWrites.map((w) => w.$1).toList();
      expect(sent, contains('POST /people/ensure'));
      expect(
        r.server.personWrites
            .firstWhere((w) => w.$1 == 'POST /people/ensure')
            .$2,
        {'kind': 'speaker', 'name': 'Nobody Known'},
      );
      expect(
        sent.any(
          (w) => w.startsWith('POST /people/id/') && w.endsWith('/fetch'),
        ),
        isTrue,
        reason: 'the new record asks its sources for a portrait and details',
      );
    });

    testWidgets('an author with no record is filed as an author', (
      tester,
    ) async {
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(),
            work: _work(WorkKind.book, creator: 'Unknown Author'),
            onTap: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('Unknown Author'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Unknown Author to your library'));
      await _until(tester, find.text('Choose a portrait'));
      expect(
        r.server.personWrites
            .firstWhere((w) => w.$1 == 'POST /people/ensure')
            .$2,
        {'kind': 'author', 'name': 'Unknown Author'},
      );
    });

    testWidgets('a server that refuses the add is heard, and the page stays', (
      tester,
    ) async {
      final r = (await tester.runAsync(_rig))!;
      r.server.refuseEnsure = 'That name cannot be filed.';
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(speaker: 'Nobody Known'),
            work: null,
            onTap: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('Nobody Known'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Nobody Known to your library'));
      final said = find.descendant(
        of: find.byType(PersonScreen),
        matching: find.text('That name cannot be filed.'),
      );
      await _until(tester, said);
      expect(said, findsOneWidget);
      expect(find.text('Add Nobody Known to your library'), findsOneWidget);
    });

    testWidgets(
      'a character the server already has is used, not made a second time',
      (tester) async {
        _tall(tester);
        final r = (await tester.runAsync(_rig))!;
        // the server has Queequeg; the phone's directory was read before and does not
        r.server.characterRows.add({
          'id': 300,
          'name': 'Queequeg',
          'image_path': '',
        });
        r.server.characterDetails[300] = {
          'id': 300,
          'name': 'Queequeg',
          'description': 'A harpooner.',
          'image_path': '',
          'aliases': [],
          'appearances': [],
          'lines': [],
        };
        await tester.pumpWidget(
          _scoped(
            r,
            QuoteChipsRow(
              quote: _quote(speaker: 'Queequeg'),
              work: Work(
                id: 2,
                kind: WorkKind.film,
                title: 'Moby Dick (1956)',
                creator: '',
                year: 1956,
                language: '',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
                details: const WorkDetails(
                  cast: [CastMember(character: 'Queequeg', actor: 'Someone')],
                ),
              ),
              onTap: (_) {},
            ),
          ),
        );
        await tester.tap(find.text('Queequeg'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Queequeg to your library'));
        await _until(tester, find.text('A harpooner.'));
        expect(find.text('A harpooner.'), findsOneWidget);
        expect(
          r.server.personWrites.map((w) => w.$1),
          isNot(contains('POST /characters')),
        );
      },
    );

    testWidgets('a character with no record can be made from its page', (
      tester,
    ) async {
      _tall(tester);
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(
          r,
          QuoteChipsRow(
            quote: _quote(speaker: 'Queequeg'),
            work: Work(
              id: 2,
              kind: WorkKind.film,
              title: 'Moby Dick (1956)',
              creator: '',
              year: 1956,
              language: '',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
              details: const WorkDetails(
                cast: [
                  CastMember(
                    character: 'Queequeg',
                    actor: 'Friedrich von Ledebur',
                  ),
                ],
              ),
            ),
            onTap: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('Queequeg'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a picture'), findsNothing);
      expect(find.text('Search your quotes for this name'), findsOneWidget);
      expect(find.text('Show their quotes'), findsNothing);
      await tester.tap(find.text('Add Queequeg to your library'));
      await _until(tester, find.text('Choose a picture'));
      expect(find.text('Choose a picture'), findsOneWidget);
      expect(
        r.server.personWrites.map((w) => w.$1),
        contains('POST /characters'),
      );
    });

    testWidgets(
      'a character\'s page names who played them, and that opens the actor',
      (tester) async {
        _tall(tester);
        final r = (await tester.runAsync(_rig))!;
        await tester.pumpWidget(
          _scoped(
            r,
            QuoteChipsRow(
              quote: _quote(speaker: 'Ishmael'),
              work: Work(
                id: 2,
                kind: WorkKind.film,
                title: 'Moby Dick (1956)',
                creator: '',
                year: 1956,
                language: '',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
                details: const WorkDetails(
                  cast: [
                    CastMember(character: 'Ishmael', actor: 'Richard Basehart'),
                  ],
                ),
              ),
              onTap: (_) {},
            ),
          ),
        );
        await tester.tap(find.text('Ishmael'));
        await tester.pumpAndSettle();
        await _settle(tester);
        expect(find.text('The narrator.'), findsOneWidget);
        expect(find.text('Call-me-Ishmael'), findsOneWidget);
        expect(find.text('PLAYED BY'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(CharacterScreen),
            matching: find.text('Richard Basehart'),
          ),
        );
        await tester.pumpAndSettle();
        await _settle(tester);
        expect(
          find.text('Actor'),
          findsOneWidget,
          reason: 'the actor\'s own page',
        );
      },
    );
  });

  testWidgets('a character page that cannot be changed from the phone draws no '
      'pencil, and says why once', (tester) async {
    _tall(tester);
    final r = (await tester.runAsync(_rig))!;
    await tester.pumpWidget(
      _scoped(
        r,
        console: false,
        QuoteChipsRow(
          quote: _quote(speaker: 'Ishmael'),
          work: _work(WorkKind.film),
          onTap: (_) {},
        ),
      ),
    );
    await tester.tap(find.text('Ishmael'));
    await tester.pumpAndSettle();
    await _until(tester, find.text('The narrator.'));
    expect(find.byTooltip('Edit Name'), findsNothing);
    expect(
      find.byTooltip('The server keeps this. Pair the phone to change it.'),
      findsNothing,
    );
    expect(
      find.text(
        'Anything without a pencil is kept on your server. Pair this phone '
        'to change it.',
      ),
      findsOneWidget,
    );
  });

  group('faces on a card', () {
    testWidgets('a stack shows only the people who have a picture', (
      tester,
    ) async {
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(r, const FaceStack(names: ['Herman Melville', 'No Portrait'])),
      );
      await _settle(tester);
      expect(find.byType(PersonFace), findsOneWidget);
    });

    testWidgets('a stack for people with no picture draws nothing', (
      tester,
    ) async {
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(r, const FaceStack(names: ['No Portrait'])),
      );
      expect(find.byType(PersonFace), findsNothing);
    });

    testWidgets(
      'a cast row has the character\'s picture, and a press opens their page',
      (tester) async {
        _tall(tester);
        final r = (await tester.runAsync(_rig))!;
        ChipFilter? got;
        await tester.pumpWidget(
          _scoped(
            r,
            WorkDetailsSection(
              onFilter: (f) => got = f,
              work: Work(
                id: 2,
                kind: WorkKind.film,
                title: 'Moby Dick (1956)',
                creator: '',
                year: 1956,
                language: '',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
                details: const WorkDetails(
                  cast: [
                    CastMember(character: 'Ishmael', actor: 'Richard Basehart'),
                  ],
                ),
              ),
            ),
          ),
        );
        await _settle(tester);
        expect(find.byType(PersonFace), findsOneWidget);
        expect(find.text('Richard Basehart as Ishmael'), findsOneWidget);
        await tester.tap(find.text('Richard Basehart as Ishmael'));
        await tester.pumpAndSettle();
        await _settle(tester);
        expect(find.text('The narrator.'), findsOneWidget);
        expect(got, isNull);
      },
    );

    testWidgets('a work tile carries the author\'s face', (tester) async {
      final r = (await tester.runAsync(_rig))!;
      await tester.pumpWidget(
        _scoped(
          r,
          WorkTile(
            work: _work(WorkKind.book, creator: 'Herman Melville'),
            onTap: () {},
          ),
        ),
      );
      await _settle(tester);
      expect(find.byType(FaceStack), findsOneWidget);
      expect(find.byType(PersonFace), findsOneWidget);
    });
  });

  group('a character\'s appearances', () {
    test(
      'carry the picture the server stores for the character there',
      () async {
        final r = await _rig();
        final c = await r.service.character(7);
        expect(
          c!.appearances.single.characterImage,
          '/covers/ishmael-in-moby-dick.jpg',
        );
      },
    );
  });

  group('editing a person', () {
    test(
      'only the fields that changed are sent, and the person comes back',
      () async {
        final r = await _rig();
        final p = await r.service.save(3, const PersonEdit(bio: 'New bio.'));
        expect(r.server.personWrites.single.$1, 'PUT /people/id/3');
        expect(r.server.personWrites.single.$2, {'bio': 'New bio.'});
        expect(p!.bio, 'New bio.');
        expect(p.born, '1819', reason: 'the rest is untouched');
      },
    );

    test('removing the portrait and the signature ask the server to', () async {
      final r = await _rig();
      await r.service.clearPortrait(3);
      await r.service.clearSignature(3);
      expect(r.server.personWrites.map((w) => w.$2), [
        {'clear_image': true},
        {'clear_signature': true},
      ]);
      expect((await r.service.person(3))!.image, '');
    });

    test('a person the server does not have is a plain error', () async {
      final r = await _rig();
      expect(() => r.service.person(99), throwsA(isA<Exception>()));
    });
  });
}
