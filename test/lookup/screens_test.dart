// What a reader with no server does: links a work, fetches its details, gives it a cover and adds one, and is told
// that this phone did the looking. The suppliers are a fake HTTP client; setup knows the library's calls.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart' show BackupPicker, PickedFile;
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/check.dart';
import 'package:tippani/lookup/doors.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/notes.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/cover_search.dart';
import 'package:tippani/tools/work_edit_service.dart';
import 'package:tippani/tools/work_lookup.dart';

import '../support/fake_metadata.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'doors_test.dart' show Covers;
import 'fake_web.dart';

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

const _volume =
    '{"id":"vol1","volumeInfo":{"title":"Fooled by Randomness","authors":["Nassim Taleb"],'
    '"description":"On luck.","publishedDate":"2004","categories":["Business"]}}';

FakeWeb _web() => FakeWeb({
  '/books/v1/volumes/vol1': json(_volume),
  'googleapis.com': json(googleVolumes),
  'openlibrary.org': json(openLibraryDocs),
  'books.google.com': picture(),
});

void main() {
  late MemoryLibrary lib;
  late Covers covers;
  late FakeWeb web;
  var keysOpened = 0;

  /// The app's doors as a phone with no server has them, around [screen].
  Future<void> open(
    WidgetTester tester,
    Widget Function(PhoneLookups phone) screen, {
    Map<String, String>? keys,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer();
    final controller = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await c.load();
      return c;
    }))!;
    final phone = PhoneLookups(FakeKeys(keys), client: web.client);
    final checks = PhoneChecks(phone, lib, covers);
    keysOpened = 0;
    await tester.pumpWidget(
      CoverScope(
        source: covers,
        child: CoverSearchScope(
          search: FallbackCoverSearch(PairedCoverSearch(controller), phone),
          child: MetadataScope(
            service: FallbackMetadataService(
              FakeMetadata()..available = false,
              checks,
            ),
            child: WorkEditScope(
              service: FallbackWorkEdit(PairedWorkEdit(controller), checks),
              child: KeysDoor(
                open: (_) async => keysOpened++,
                child: MaterialApp(home: screen(phone)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<Work> book([String title = 'Fooled by Randomness']) async {
    lib = MemoryLibrary();
    covers = Covers();
    web = _web();
    return lib.addWork(WorkDraft(title: title, kind: WorkKind.book));
  }

  Widget page(Work w) =>
      WorkScreen(store: lib, workId: w.id, picker: _NoPicker());

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    // a fake supplier's answer is read from a stream, which finishes only when real time is let through
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a book is linked and its details fetched', (tester) async {
    final w = await book();
    await open(tester, (_) => page(w));
    await press(tester, find.text('Find it online'));
    expect(find.text('Looked up by this phone.'), findsOneWidget);
    // the Google Books one, which is the one a book can be checked against again
    await press(tester, find.text('Fooled by Randomness').first);
    await press(tester, find.text('Link'));

    await press(tester, find.text('Fetch metadata'));
    expect(find.text('Looked up by this phone.'), findsOneWidget);
    expect(find.textContaining('On luck.'), findsWidgets);
    await press(tester, find.textContaining('Apply '));
    final held = (await lib.work(w.id))!;
    expect(held.details.description, 'On luck.');
    expect(held.year, 2004);
    expect(web.urls.map((u) => u.host), isNot(contains('q.example.org')));
  });

  testWidgets('a film with no key is told so, and shown the way to it', (
    tester,
  ) async {
    lib = MemoryLibrary();
    covers = Covers();
    web = _web();
    final w = await lib.addWork(
      const WorkDraft(title: 'The Matrix', kind: WorkKind.film),
    );
    await open(tester, (_) => page(w));
    await press(tester, find.text('Find it online'));
    expect(
      find.text(
        "Couldn't fetch: Films and shows need a TheTVDB or TMDB key on this "
        'phone',
      ),
      findsOneWidget,
    );
    await press(tester, find.text('Book and film lookups'));
    expect(keysOpened, 1);
  });

  testWidgets('a cover is found online and kept on the phone', (tester) async {
    final w = await book();
    await open(tester, (_) => page(w));
    await press(tester, find.byKey(const ValueKey('work-cover')));
    await press(tester, find.text('Find one online'));
    expect(find.text('Looked up by this phone.'), findsOneWidget);
    // the first is the source's filter chip, the second the picture under it
    await press(tester, find.text('Google Books').at(1));
    await press(tester, find.text('Use it'));
    final held = (await lib.work(w.id))!;
    expect(held.cover, isNotEmpty);
    expect(covers.kept[held.cover], jpeg());
  });

  testWidgets('a book is looked up while being added', (tester) async {
    await book('x');
    await open(
      tester,
      (phone) => WorkFormScreen(
        store: lib,
        lookup: FallbackWorkLookup(const _NoServerLookup(), phone),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'Fooled');
    await tester.pumpAndSettle();
    await press(tester, find.text('Look up details'));
    expect(find.text('Looked up by this phone.'), findsOneWidget);
    await press(tester, find.text('Fooled by Randomness').first);
    await press(tester, find.byTooltip('Save'));
    final saved = (await lib.works()).firstWhere(
      (w) => w.title == 'Fooled by Randomness',
    );
    expect(saved.creator, 'Nassim Taleb, Second Author');
  });
}

class _NoServerLookup implements WorkLookup {
  const _NoServerLookup();

  @override
  bool get available => false;

  @override
  Future<List<WorkMatch>> find(
    WorkKind kind,
    String title, {
    String creator = '',
  }) async => const [];
}
