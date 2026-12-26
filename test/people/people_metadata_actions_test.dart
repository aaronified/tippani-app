import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_console.dart';
import '../support/fake_server.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// A real client against the fake server, so a press goes all the way to a request and back.
class _Rig {
  _Rig(this.server, this.directory, this.service, this.console);
  final FakeServer server;
  final PairedPeopleDirectory directory;
  final PairedPeopleService service;
  final PairedPeopleConsole console;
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
  final dir = await Directory.systemTemp.createTemp('tippani_meta');
  addTearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // a picture file may still be open on Windows
    }
  });
  server.people['author'] = [
    {'id': 3, 'name': 'Herman Melville', 'image_path': ''},
  ];
  server.characterRows.add({'id': 7, 'name': 'Ishmael', 'image_path': ''});
  server.covers[FakeServer.linkedPicture] = _png;
  server.personDetails[3] = {
    'id': 3,
    'name': 'Herman Melville',
    'kinds': ['author'],
    'sort_name': 'Melville, Herman',
    'image_path': '',
    'signature_path': '',
    'aliases': <String>[],
    'credits': [],
    'roles': [],
    'lines': [],
  };
  server.characterDetails[7] = {
    'id': 7,
    'name': 'Ishmael',
    'image_path': '',
    'aliases': <String>[],
    'appearances': [
      {
        'cast_id': 21,
        'kind': 'movie',
        'work_id': 2,
        'work_title': 'Moby Dick (1956)',
        'character': 'Ishmael',
        'image': FakeServer.linkedPicture,
      },
      {
        'cast_id': 22,
        'kind': 'book',
        'work_id': 1,
        'work_title': 'Moby-Dick',
        'character': 'Ishmael',
        'image': '',
      },
    ],
    'lines': [],
  };
  final directory = PairedPeopleDirectory(
    controller,
    CoverCache(controller, folder: Directory('${dir.path}/covers')),
    folder: Directory('${dir.path}/people'),
  );
  await directory.ready();
  return _Rig(
    server,
    directory,
    PairedPeopleService(controller),
    PairedPeopleConsole(controller),
  );
}

Widget _app(_Rig r, Widget home) => MaterialApp(
  builder: (context, page) => PeopleDirectoryScope(
    directory: r.directory,
    child: PeopleServiceScope(
      service: r.service,
      child: PeopleConsoleScope(console: r.console, child: page!),
    ),
  ),
  home: home,
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Presses [field]'s pencil on the page, types over what is there, and presses its tick.
Future<void> _change(WidgetTester tester, String field, String text) async {
  await tester.tap(find.byTooltip('Edit $field'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip('Save $field'));
  await _settle(tester);
}

/// Presses a tool pill at the foot of the page, scrolling to it first as a reader would.
Future<void> _openMenu(WidgetTester tester, String item) async {
  await tester.ensureVisible(find.text(item));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

/// Picks a work on the strip and presses "Remove from this work" under it.
Future<void> _leave(WidgetTester tester, String work) async {
  await tester.tap(find.text(work));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Remove from this work'));
}

Future<_Rig> _openPerson(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final r = (await tester.runAsync(_rig))!;
  await tester.pumpWidget(
    _app(r, PersonScreen(id: 3, name: 'Herman Melville', onFilter: (_) {})),
  );
  await _settle(tester);
  return r;
}

Future<_Rig> _openCharacter(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final r = (await tester.runAsync(_rig))!;
  await tester.pumpWidget(
    _app(r, CharacterScreen(id: 7, name: 'Ishmael', onFilter: (_) {})),
  );
  await _settle(tester);
  return r;
}

/// Presses through the picture choice to "From a link", types [url] and confirms.
Future<void> _pasteLink(WidgetTester tester, String url) async {
  await tester.tap(find.text('From a link'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), url);
  await tester.tap(find.text('Save'));
  await _settle(tester);
}

int _onWorks(_Rig r) =>
    (r.server.characterDetails[7]!['appearances'] as List).length;

Finder _inSheet(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a picture from a link', () {
    testWidgets('a person\'s portrait is set from an address', (tester) async {
      final r = await _openPerson(tester);
      await _openMenu(tester, 'Choose a portrait');
      await _pasteLink(tester, 'https://example.org/melville.jpg');
      expect(r.server.personWrites.last.$1, 'PUT /people/id/3');
      expect(r.server.personWrites.last.$2, {
        'image_url': 'https://example.org/melville.jpg',
      });
      expect(
        r.server.personDetails[3]!['image_path'],
        FakeServer.linkedPicture,
      );
      expect(
        r.directory.anyPerson('Herman Melville')?.image,
        FakeServer.linkedPicture,
        reason:
            'the faces elsewhere pick the new portrait up without a restart',
      );
    });

    testWidgets('an address the server cannot fetch is told in its words', (
      tester,
    ) async {
      final r = await _openPerson(tester);
      r.server.refuseImageLink = 'that picture could not be fetched';
      await _openMenu(tester, 'Choose a portrait');
      await _pasteLink(tester, 'https://example.org/nothing.jpg');
      expect(
        find.text("Couldn't fetch: that picture could not be fetched"),
        findsOneWidget,
      );
      expect(r.server.personDetails[3]!['image_path'], '');
    });

    testWidgets('a character\'s picture is set from an address', (
      tester,
    ) async {
      final r = await _openCharacter(tester);
      await _openMenu(tester, 'Choose a picture');
      await _pasteLink(tester, 'https://example.org/ishmael.jpg');
      expect(r.server.characterWrites.single.$1, 'PUT /characters/7/image');
      expect(r.server.characterWrites.single.$2, {
        'image_url': 'https://example.org/ishmael.jpg',
      });
      expect(
        r.directory.characterImage('Ishmael'),
        FakeServer.linkedPicture,
        reason: 'the chips elsewhere pick the new picture up',
      );
    });

    testWidgets('a character address the server refuses is told in its words', (
      tester,
    ) async {
      final r = await _openCharacter(tester);
      r.server.refuseImageLink = 'that picture could not be fetched';
      await _openMenu(tester, 'Choose a picture');
      await _pasteLink(tester, 'https://example.org/nope.jpg');
      expect(
        find.text("Couldn't fetch: that picture could not be fetched"),
        findsOneWidget,
      );
    });
  });

  group('a picture from one of the character\'s appearances', () {
    testWidgets(
      'only the appearances with a picture are offered, and one is chosen',
      (tester) async {
        final r = await _openCharacter(tester);
        await _openMenu(tester, 'Choose a picture');
        expect(_inSheet('Moby Dick (1956)'), findsOneWidget);
        expect(
          _inSheet('Moby-Dick'),
          findsNothing,
          reason: 'the book has no picture to promote',
        );
        await tester.tap(_inSheet('Moby Dick (1956)'));
        await _settle(tester);
        expect(r.server.characterWrites.single.$2, {'cast_id': 21});
        expect(r.directory.characterImage('Ishmael'), FakeServer.linkedPicture);
      },
    );
  });

  group('looking up a signature', () {
    String pngAddress() => 'data:image/png;base64,${base64Encode(_png)}';

    testWidgets('what is found is shown, and kept only when accepted', (
      tester,
    ) async {
      final r = await _openPerson(tester);
      r.server.signatureLookup = pngAddress();
      await _openMenu(tester, 'Look up a signature');
      expect(find.byType(Image), findsOneWidget);
      expect(r.server.signatureUploads, isEmpty, reason: 'not kept yet');
      await tester.tap(find.text('Keep this signature'));
      await _settle(tester);
      expect(r.server.signatureUploads.single, contains('wikidata'));
      expect(r.server.personDetails[3]!['signature_path'], isNotEmpty);
      expect(find.text('Remove the signature'), findsOneWidget);
    });

    testWidgets('a found signature can be discarded', (tester) async {
      final r = await _openPerson(tester);
      r.server.signatureLookup = pngAddress();
      await _openMenu(tester, 'Look up a signature');
      await tester.tap(find.text('Discard'));
      await _settle(tester);
      expect(r.server.signatureUploads, isEmpty);
      expect(r.server.personDetails[3]!['signature_path'], '');
    });

    testWidgets('no signature found is said plainly', (tester) async {
      final r = await _openPerson(tester);
      await _openMenu(tester, 'Look up a signature');
      await tester.pump();
      expect(
        find.text('Wikidata has no signature for this person'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
      expect(r.server.signatureUploads, isEmpty);
    });
  });

  group('a character and the works it is on', () {
    testWidgets(
      'the works offered print their year as the work page does: BCE, and c. for a guess',
      (tester) async {
        final r = await _openCharacter(tester);
        r.server.seed('/books', {
          'title': 'The Republic',
          'published_year': -375,
          'published_circa': true,
        });
        r.server.seed('/movies', {'title': 'Metropolis', 'release_year': 1927});
        await _openMenu(tester, 'Add to a work');
        expect(_inSheet('Book · c. 375 BCE'), findsOneWidget);
        expect(_inSheet('Film · 1927'), findsOneWidget);
      },
    );

    testWidgets(
      'a work from the library is chosen, and the character is on it',
      (tester) async {
        final r = await _openCharacter(tester);
        r.server.seed('/books', {'title': 'Moby-Dick'}, id: 1);
        r.server.seed('/movies', {'title': 'Moby Dick (1956)'}, id: 2);
        final casablanca = r.server.seed('/movies', {'title': 'Casablanca'});
        await _openMenu(tester, 'Add to a work');
        expect(
          _inSheet('Moby-Dick'),
          findsNothing,
          reason: 'they are already in the book, so it is not offered',
        );
        expect(_inSheet('Moby Dick (1956)'), findsNothing);
        expect(_inSheet('Casablanca'), findsOneWidget);
        expect(r.server.characterWrites, isEmpty);
        await tester.tap(_inSheet('Casablanca'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Humphrey Bogart');
        await tester.tap(find.text('Add'));
        await _settle(tester);
        expect(r.server.characterWrites.single.$1, 'POST /characters/7/works');
        expect(r.server.characterWrites.single.$2, {
          'kind': 'movie',
          'work_id': casablanca,
          'actor': 'Humphrey Bogart',
        });
        expect(
          find.text('Played by Humphrey Bogart'),
          findsOneWidget,
          reason: 'named on its tile in the strip',
        );
      },
    );

    testWidgets('a book needs no actor', (tester) async {
      final r = await _openCharacter(tester);
      final book = r.server.seed('/books', {'title': 'Typee'});
      await _openMenu(tester, 'Add to a work');
      await tester.tap(_inSheet('Typee'));
      await _settle(tester);
      expect(r.server.characterWrites.single.$2, {
        'kind': 'book',
        'work_id': book,
      });
    });

    testWidgets(
      'leaving a work asks what to do about the quotes that name them',
      (tester) async {
        final r = await _openCharacter(tester);
        r.server.quotesNamingCharacter[22] = 3;
        await _leave(tester, 'Moby-Dick');
        await _settle(tester);
        expect(
          find.text('3 quotes on Moby-Dick still name Ishmael'),
          findsOneWidget,
        );
        expect(
          r.server.characterWrites.single.$1,
          'DELETE /characters/7/works/22',
          reason: 'the first press goes without a choice and is refused',
        );
        await tester.enterText(find.byType(TextField), 'The narrator');
        await tester.tap(find.text('Rename them and remove'));
        await _settle(tester);
        expect(
          r.server.characterWrites.last.$2,
          'quotes=replace&to=The+narrator',
        );
        expect(find.text('Taken off Moby-Dick'), findsOneWidget);
        expect(_onWorks(r), 1, reason: 'they are off the work');
      },
    );

    testWidgets('the speaker can be cleared instead', (tester) async {
      final r = await _openCharacter(tester);
      r.server.quotesNamingCharacter[22] = 1;
      await _leave(tester, 'Moby-Dick');
      await _settle(tester);
      await tester.tap(find.text('or leave the quote with no speaker'));
      await _settle(tester);
      expect(r.server.characterWrites.last.$2, 'quotes=clear');
    });

    testWidgets('a work with no quotes on it is left at once', (tester) async {
      final r = await _openCharacter(tester);
      await _leave(tester, 'Moby-Dick');
      await _settle(tester);
      expect(r.server.characterWrites.single.$2, '');
      expect(find.text('Taken off Moby-Dick'), findsOneWidget);
    });

    testWidgets('backing out of the choice leaves them on the work', (
      tester,
    ) async {
      final r = await _openCharacter(tester);
      r.server.quotesNamingCharacter[22] = 2;
      await _leave(tester, 'Moby-Dick');
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(r.server.characterWrites.length, 1);
      expect(_onWorks(r), 2);
    });
  });

  group('editing a person', () {
    testWidgets('the name it sorts under is shown, changed and saved', (
      tester,
    ) async {
      final r = await _openPerson(tester);
      expect(
        find.text('Melville, Herman'),
        findsOneWidget,
        reason: 'the stored sort name is on the page',
      );
      await _change(tester, 'Sort name', 'Melville, H.');
      expect(r.server.personWrites.last.$1, 'PUT /people/id/3');
      expect(
        (r.server.personWrites.last.$2 as Map)['sort_name'],
        'Melville, H.',
      );
      expect(r.server.personDetails[3]!['sort_name'], 'Melville, H.');
    });

    testWidgets('emptying it asks for the name to sort as itself', (
      tester,
    ) async {
      final r = await _openPerson(tester);
      await _change(tester, 'Sort name', '');
      expect((r.server.personWrites.last.$2 as Map)['sort_name'], '');
    });
  });

  group('what is written here reaches the faces elsewhere', () {
    testWidgets('saving a person\'s details reads the people again', (
      tester,
    ) async {
      final r = await _openPerson(tester);
      final before = r.server.peopleReads;
      await tester.tap(find.byTooltip('Edit Name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'H. Melville');
      await tester.pump();
      await tester.tap(find.byTooltip('Save Name'));
      await _settle(tester);
      expect(r.server.peopleReads, greaterThan(before));
    });

    testWidgets('a change made in the console reads the people again', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = (await tester.runAsync(_rig))!;
      final console = FakeConsole();
      await tester.pumpWidget(
        _app(r, PeopleConsoleScreen(console: console, onFilter: (_) {})),
      );
      await _settle(tester);
      final before = r.server.peopleReads;
      // the rows' menus come first, the bar's last: this is the third row's
      await tester.tap(find.byTooltip('More').at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').last);
      await _settle(tester);
      expect(console.calls, ['deletePerson 3']);
      expect(
        r.server.peopleReads,
        greaterThan(before),
        reason: 'the faces and chips elsewhere drop the removed person',
      );
    });
  });

  group('a page the server cannot give', () {
    Future<_Rig> openWith(
      WidgetTester tester,
      int id,
      String name, {
      int? refuse,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = (await tester.runAsync(_rig))!;
      r.server.refuseReadsWith = refuse;
      await tester.pumpWidget(
        _app(r, PersonScreen(id: id, name: name, onFilter: (_) {})),
      );
      await _settle(tester);
      return r;
    }

    testWidgets('a failing server is said in a plain sentence with Try again, '
        'and its own word is kept behind Details', (tester) async {
      final r = await openWith(tester, 3, 'Herman Melville', refuse: 500);
      expect(
        find.text('Could not load this page from the server.'),
        findsOneWidget,
      );
      expect(find.text('broken'), findsNothing);
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(find.text('broken'), findsOneWidget);
      r.server.refuseReadsWith = null;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(
        find.text('Could not load this page from the server.'),
        findsNothing,
      );
    });

    testWidgets('a failing server\'s page says why in plain words, under '
        'what could not be done', (tester) async {
      await openWith(tester, 3, 'Herman Melville', refuse: 500);
      final what = find.text('Could not load this page from the server.');
      final why = find.text('The server could not do that.');
      expect(why, findsOneWidget);
      expect(
        tester.getTopLeft(why).dy,
        greaterThan(tester.getTopLeft(what).dy),
      );
      expect(tester.getCenter(what).dx, closeTo(400, 1));
    });

    testWidgets('a person the server does not know is said in words, not as '
        '"not found"', (tester) async {
      await openWith(tester, 99, 'Nobody Known');
      expect(find.text('not found'), findsNothing);
      expect(
        find.text('Nobody Known is not in your library yet.'),
        findsOneWidget,
      );
    });
  });
}
