import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/kind_fields.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/share/share_picture.dart';
import 'package:tippani/share/share_subject.dart';
import 'package:tippani/share/share_people.dart';

import '../support/fake_server.dart';

/// A 1x1 PNG, so a face has real bytes.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _People implements SharePeopleSource {
  _People(this.people);

  final SharePeople people;

  @override
  bool get available => true;
  int asked = 0;

  @override
  Future<SharePeople> forQuote(Quote quote, Work? work) async {
    asked++;
    return people;
  }
}

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<PickedFile?> pick() async => null;
}

Quote _quote({int? workId = 1}) => Quote(
  id: 7,
  workId: workId,
  text: 'Simplify, simplify.',
  translation: '',
  language: '',
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: 'blue',
  favorite: false,
  notedAt: DateTime.utc(2026, 11, 6, 12),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
);

Work _walden() => Work(
  id: 1,
  kind: WorkKind.book,
  title: 'Walden',
  creator: 'Thoreau',
  year: 1854,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Future<void> _open(WidgetTester tester, SharePeopleSource? source) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: PeopleScope(
        source: source,
        child: ShareScreen(
          subject: QuoteShare(_quote(), _walden()),
          picker: _Picker(),
          copy: (t) async {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _face = '0123456789abcdef.png';
const _sign = 'fedcba9876543210.png';

/// A paired phone that knows Tagore, with what it has of their pictures, and then a server that stops answering:
/// what sharing offers, and how many requests it made. [knownLost] has the app find that out before the share.
Future<(SharePeople, int)> _outOfReach({
  String role = 'speaker',
  String signature = _sign,
  int? looked,
  bool knownLost = false,
}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer()..features.add('cover-thumbnails');
  server.coverPicture(_face, 800, 800);
  server.coverPicture(_sign, 800, 200);
  server.people[role] = [
    {
      'name': 'Rabindranath Tagore',
      'image_path': _face,
      'signature_path': signature,
    },
  ];
  final controller = AppController(
    SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    clientFactory: server.factory,
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My phone');
  await controller.refresh();
  final dir = await Directory.systemTemp.createTemp('tippani_share');
  addTearDown(() => dir.delete(recursive: true).catchError((Object _) => dir));
  final covers = CoverCache(
    controller,
    folder: Directory('${dir.path}/covers'),
  );
  final directory = PairedPeopleDirectory(
    controller,
    covers,
    folder: Directory('${dir.path}/covers'),
  );
  await directory.ready();
  // what looking at the person's page leaves on the phone: the originals, or small copies [looked] pixels wide
  for (final name in [_face, if (signature.isNotEmpty) _sign]) {
    looked == null
        ? await covers.fileFor(name)
        : await covers.tileFor(name, looked);
  }
  server.unreachable = true;
  if (knownLost) await controller.refresh();
  final before = server.requests.length;
  final got = await PairedSharePeople(controller, directory).forQuote(
    Quote(
      id: 7,
      workId: null,
      text: 'Nationalism is a great menace.',
      translation: '',
      language: '',
      speaker: 'Rabindranath Tagore',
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
    ),
    null,
  );
  return (got, server.requests.length - before);
}

/// A letter kept on a board, with everything a letter can say about itself.
final _letter = Quote(
  id: 9,
  workId: null,
  text: 'Nationalism is a great menace.',
  translation: '',
  language: '',
  speaker: 'Rabindranath Tagore',
  chapter: 'A lecture tour',
  location: 'Kobe',
  note: '',
  color: 'blue',
  favorite: false,
  notedAt: DateTime.utc(2026, 11, 6, 12),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
  kindFields: const KindFields(
    kind: 'letter',
    occasionDate: '1916-06',
    recipient: 'Yone Noguchi',
    workTitle: 'Nationalism',
  ),
);

void main() {
  test('out of reach of the server, a person with no signature still has their '
      'photo offered', () async {
    final (got, _) = await _outOfReach(signature: '');
    expect(got.faces.map((f) => f.name), ['Rabindranath Tagore']);
    expect(got.signature, isNull);
  });

  test('out of reach of the server, the small copies the person page kept are '
      'enough for the photo and the signature', () async {
    final (got, _) = await _outOfReach(looked: 240);
    expect(got.faces.map((f) => f.name), ['Rabindranath Tagore']);
    expect(got.signature?.name, 'Rabindranath Tagore');
  });

  test('a quote of no work takes the photo and signature of a person saved as '
      'an author', () async {
    final (got, _) = await _outOfReach(role: 'author');
    expect(got.faces.map((f) => f.name), ['Rabindranath Tagore']);
    expect(got.signature?.name, 'Rabindranath Tagore');
  });

  test('credited names are split on commas, semicolons, & and and', () {
    expect(splitCredits('Ann Lee, Bo Kim & Cy Doe and Di Fox'), [
      'Ann Lee',
      'Bo Kim',
      'Cy Doe',
      'Di Fox',
    ]);
    expect(splitCredits('  '), isEmpty);
    expect(splitCredits('Ann; ann'), ['Ann']);
  });

  testWidgets('with nothing on the server there are no portrait options', (
    tester,
  ) async {
    await _open(tester, _People(SharePeople.none));
    expect(find.widgetWithText(FilterChip, 'Portrait backdrop'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Swap sides'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Signature'), findsNothing);
    expect(find.widgetWithText(SwitchListTile, 'Quote colour'), findsOneWidget);
  });

  testWidgets('with no people source the picture still opens', (tester) async {
    await _open(tester, null);
    expect(find.text('“Simplify, simplify.”'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Portrait backdrop'), findsNothing);
  });

  testWidgets('a portrait and a signature offer Backdrop, Swap and Signature', (
    tester,
  ) async {
    final people = _People(
      SharePeople(
        faces: [ShareFace('Thoreau', _png)],
        signature: ShareFace('Thoreau', _png),
      ),
    );
    await _open(tester, people);
    expect(people.asked, 1);
    expect(
      find.widgetWithText(FilterChip, 'Portrait backdrop'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilterChip, 'Swap sides'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Signature'), findsOneWidget);
    // no characters, so no Actor / Character switch
    expect(find.text('Character'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, 'Portrait backdrop'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilterChip>(
            find.widgetWithText(FilterChip, 'Portrait backdrop'),
          )
          .selected,
      isTrue,
    );
  });

  testWidgets('switching the author off takes the portrait options with it', (
    tester,
  ) async {
    final people = _People(SharePeople(faces: [ShareFace('Thoreau', _png)]));
    await _open(tester, people);
    expect(
      find.widgetWithText(FilterChip, 'Portrait backdrop'),
      findsOneWidget,
    );
    // the credit is switched under Include on a words format; the picture follows
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Author'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Picture'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Portrait backdrop'), findsNothing);
  });

  testWidgets('actor and character pictures offer the switch', (tester) async {
    final people = _People(
      SharePeople(
        faces: [ShareFace('Actor', _png)],
        characterFaces: [ShareFace('Role', _png)],
      ),
    );
    await _open(tester, people);
    // a book has no cast, but the source answered with both, so the switch is offered
    expect(find.text('Actor'), findsOneWidget);
    expect(find.text('Character'), findsOneWidget);
  });

  test('once the app knows the server is out of reach, sharing asks it '
      'nothing and uses the kept copies', () async {
    final (got, asked) = await _outOfReach(looked: 240, knownLost: true);
    expect(got.faces.map((f) => f.name), ['Rabindranath Tagore']);
    expect(got.signature?.name, 'Rabindranath Tagore');
    expect(asked, 0);
  });

  testWidgets('a board quote offers its source, date and place on the '
      'picture, and a chip takes one off', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ShareScreen(
          subject: QuoteShare(_letter, null),
          picker: _Picker(),
          copy: (t) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    const parts = [
      'Letter to Yone Noguchi',
      'Nationalism',
      'A lecture tour',
      'June 1916',
      'KOBE',
    ];
    Finder onPicture(String words) => find.descendant(
      of: find.byType(SharePicture),
      matching: find.textContaining(words, findRichText: true),
    );
    for (final words in parts) {
      expect(onPicture(words), findsWidgets, reason: words);
    }
    for (final chip in ['Source title', 'When', 'Occasion', 'Place', 'To']) {
      expect(find.widgetWithText(FilterChip, chip), findsOneWidget);
    }
    await tester.tap(find.widgetWithText(FilterChip, 'When'));
    await tester.tap(find.widgetWithText(FilterChip, 'Place'));
    await tester.pumpAndSettle();
    expect(onPicture('June 1916'), findsNothing);
    expect(onPicture('KOBE'), findsNothing);
    expect(onPicture('A lecture tour'), findsWidgets);
  });
}
