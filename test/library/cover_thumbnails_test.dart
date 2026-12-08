// A shelf draws a cover from a small copy the server makes (`GET /covers/{file}?w=N`, Tippani ADR-0951; the app's side
// is ADR-0073), and the work page and the full-screen view from the original. Driven through the cover cache and the
// tile widget against the fake server speaking the thumbnail contract (and as an older server that ignores `w`).
//
// This file knows the cover route and its `w`, and the name of the folder the small copies are kept in, because what
// was downloaded, at what size, and what Android's backup leaves out are what is under test and none of it is on the
// screen. The backup rules are read from the app's own resource files for the same reason: they are what Android reads.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_keeper.dart';
import 'package:tippani/people/file_art.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/people/picture.dart';
import 'package:tippani/screens/anthology_tools.dart';
import 'package:tippani/screens/boards_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/png.dart';

const name = '0123456789abcdef.png';
const other = 'fedcba9876543210.png';

class Rig {
  Rig(this.server, this.controller, this.dir);
  final FakeServer server;
  final AppController controller;
  final Directory dir;
  late CoverCache cache = fresh();

  /// A cache as the app makes one when it opens: nothing in memory, the same folders.
  CoverCache fresh() =>
      CoverCache(controller, folder: Directory('${dir.path}/covers'));

  Directory get thumbs => Directory('${dir.path}/cover_thumbs');
}

Future<Rig> rig({bool thumbnails = true}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  if (thumbnails) server.features.add('cover-thumbnails');
  final controller = AppController(
    SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    clientFactory: server.factory,
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My phone');
  // the app asks the server what it can do when it opens
  await controller.refresh();
  final dir = await Directory.systemTemp.createTemp('tippani_thumbs');
  addTearDown(() => dir.delete(recursive: true).catchError((Object _) => dir));
  return Rig(server, controller, dir);
}

Work work({String cover = name}) => Work(
  id: 1,
  kind: WorkKind.book,
  title: 'Walden',
  creator: '',
  year: null,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: 3,
  cover: cover,
);

void main() {
  test('a tile asks for a small copy, a fraction of the original', () async {
    final r = await rig();
    final original = r.server.coverPicture(name, 1500, 2250);

    // a 56-point tile on a phone of one pixel a point: 64 pixels across
    final file = await r.cache.tileFor(name, 64);

    expect(r.server.coverAsks, ['$name?w=120']);
    final bytes = await file!.readAsBytes();
    expect(pngSize(bytes), (120, 180));
    expect(bytes.length * 50, lessThan(original.length));
    expect(r.server.bytesServed('/covers/$name'), bytes.length);
  });

  test('on a dense screen the same tile asks for the next size', () async {
    final r = await rig();
    r.server.coverPicture(name, 1500, 2250);
    // 56 points at 2.75 pixels a point, rounded up as the tile decodes it
    final file = await r.cache.tileFor(name, 160);
    expect(r.server.coverAsks, ['$name?w=240']);
    expect(pngSize(await file!.readAsBytes()).$1, 240);
  });

  test(
    'the full-screen view gets the original, never the small copy',
    () async {
      final r = await rig();
      final original = r.server.coverPicture(name, 1500, 2250);
      final small = await r.cache.tileFor(name, 64);

      final full = await r.cache.fileFor(name);

      expect(r.server.coverAsks, ['$name?w=120', name]);
      expect(await full!.readAsBytes(), original);
      expect(full.path, isNot(small!.path));
      // and once the original is here, a tile draws from it with no request
      expect(await r.cache.tileFor(name, 64), full);
      expect(r.server.coverAsks, hasLength(2));
    },
  );

  test('a server that cannot make small copies is asked for the original, with no w', () async {
    final r = await rig(thumbnails: false);
    final original = r.server.coverPicture(name, 1500, 2250);

    final file = await r.cache.tileFor(name, 64);

    expect(r.server.coverAsks, [name]);
    expect(await file!.readAsBytes(), original);
    expect(
      r.thumbs.existsSync() &&
          r.thumbs.listSync(recursive: true).whereType<File>().isNotEmpty,
      isFalse,
    );
  });

  test('a tile that grows fetches a wider copy; one that shrinks or comes back asks nothing', () async {
    final r = await rig();
    r.server.coverPicture(name, 1500, 2250);

    await r.cache.tileFor(name, 64);
    final wider = await r.cache.tileFor(name, 200);
    expect(pngSize(await wider!.readAsBytes()).$1, 240);
    await r.cache.tileFor(name, 64);
    await r.cache.tileFor(name, 230);
    expect(r.server.coverAsks, ['$name?w=120', '$name?w=240']);
    // wider than the widest copy: the original
    await r.cache.tileFor(name, 700);
    expect(r.server.coverAsks.last, name);
  });

  test('a GIF\'s small copy comes as a PNG and is kept as one, found again, and goes with its cover', () async {
    final r = await rig();
    const gif = '00112233445566ff.gif';
    r.server.coverPicture(gif, 1500, 2250);

    final file = await r.cache.tileFor(gif, 64);

    expect(r.server.coverAsks, ['$gif?w=120']);
    expect(file!.path, endsWith('/00112233445566ff.png'));
    expect(pngSize(await file.readAsBytes()), (120, 180));
    // the app opens again: the copy is found on the phone, not asked for again
    final again = r.fresh();
    expect((await again.tileFor(gif, 64))!.path, file.path);
    expect(await again.kept(gif), isTrue);
    expect(r.server.coverAsks, hasLength(1));
    // still in use: kept; then the cover goes, and its copy with it
    await again.dropThumbsExcept({gif});
    expect(file.existsSync(), isTrue);
    await again.discard(gif);
    expect(file.existsSync(), isFalse);
  });

  test(
    'a WebP the server cannot shrink comes whole, and is kept as what it is',
    () async {
      final r = await rig();
      const webp = '00112233445566ee.webp';
      final original = r.server.coverPicture(webp, 1500, 2250);
      final file = await r.cache.tileFor(webp, 64);
      expect(file!.path, endsWith('.webp'));
      expect(await file.readAsBytes(), original);
    },
  );

  test('a picture no wider than the tile comes back as it is', () async {
    final r = await rig();
    final original = r.server.coverPicture(name, 100, 150);
    final file = await r.cache.tileFor(name, 64);
    expect(await file!.readAsBytes(), original);
  });

  test('a copy already on the phone makes no request, after the app opens again too', () async {
    final r = await rig();
    r.server.coverPicture(name, 1500, 2250);
    final first = await r.cache.tileFor(name, 64);
    final again = r.fresh();
    final file = await again.tileFor(name, 64);
    expect(file!.path, first!.path);
    expect(r.server.coverAsks, hasLength(1));
    expect(await again.kept(name), isTrue);
    expect(await again.keptOriginal(name), isFalse);
  });

  test('two tiles asking at once share one request, and one nobody waits for is not made', () async {
    final r = await rig();
    r.server.coverPicture(name, 1500, 2250);
    await Future.wait([r.cache.tileFor(name, 64), r.cache.tileFor(name, 64)]);
    expect(r.server.coverAsks, hasLength(1));
  });

  test('a cover kept from Audiobookshelf is drawn from the phone and never asked of the server', () async {
    final r = await rig();
    final kept = await r.cache.keepLocal(noisePng(400, 400), 'cover.webp');
    final file = await r.cache.tileFor(kept, 64);
    expect(file, isNotNull);
    expect(r.server.coverAsks, isEmpty);
  });

  test('a cover that goes takes its small copies with it', () async {
    final r = await rig();
    r.server.coverPicture(name, 1500, 2250);
    r.server.coverPicture(other, 1500, 2250);
    await r.cache.tileFor(name, 64);
    await r.cache.tileFor(name, 200);
    await r.cache.tileFor(other, 64);
    List<String> files() => [
      for (final f in r.thumbs.listSync(recursive: true).whereType<File>())
        f.uri.pathSegments.last,
    ]..sort();
    expect(files(), [other, name, name]..sort());

    await r.cache.discard(other);
    expect(files(), [name, name]);

    // the library's work now has another cover: the old one's copies go after the next sync
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    await lib.setWorkServerId(w.id, 3);
    await lib.setWorkCover(w.id, other);
    await keepWorkExtras(lib, r.cache, _NoDetails());
    expect(files(), [other], reason: 'the shelf keeps the new cover small');
    expect(r.server.coverAsks.last, '$other?w=240');
  });

  test(
    'Android\'s backup leaves the small copies out, and keeps the covers',
    () async {
      final r = await rig();
      r.server.coverPicture(name, 1500, 2250);
      await r.cache.tileFor(name, 64);
      // the small copies are kept beside the covers folder, in their own
      final kept = r.thumbs.listSync(recursive: true).whereType<File>().single;
      expect(kept.path, startsWith('${r.dir.path}/cover_thumbs/'));
      final folder = r.thumbs.uri.pathSegments.where((s) => s.isNotEmpty).last;
      for (final rules in [
        'android/app/src/main/res/xml/backup_rules.xml',
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      ]) {
        final xml = File(rules).readAsStringSync();
        final excluded = RegExp(r'<exclude domain="file" path="([^"]+)" />')
            .allMatches(xml)
            .map((m) => m[1])
            .toList();
        final sections = RegExp(
          '<(full-backup-content|cloud-backup|device-transfer)>',
        ).allMatches(xml).length;
        expect(
          excluded.where((p) => p == folder),
          hasLength(sections),
          reason: rules,
        );
        expect(excluded, isNot(contains('covers')), reason: rules);
      }
    },
  );

  testWidgets('a small copy decodes and draws at the size of its tile', (
    tester,
  ) async {
    final r = (await tester.runAsync(rig))!;
    r.server.coverPicture(name, 1500, 2250);
    final file = (await tester.runAsync(() => r.cache.tileFor(name, 64)))!;
    final codec = (await tester.runAsync(
      () async => ui.instantiateImageCodec(await file.readAsBytes()),
    ))!;
    final frame = (await tester.runAsync(codec.getNextFrame))!;
    expect(frame.image.width, 120);
    frame.image.dispose();

    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: CoverScope(
          source: r.cache,
          child: Scaffold(
            body: Center(
              child: WorkCover(work: work(), fallback: const Text('monogram')),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text('monogram'),
      findsNothing,
      reason: 'kept: drawn in the first frame',
    );
    expect(find.byType(Image), findsOneWidget);
    expect(r.server.coverAsks, ['$name?w=120']);
  });

  testWidgets(
    'a tile on a dense screen asks for more pixels, and a tile that grows asks again',
    (tester) async {
      final source = _Recording();
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      Widget tile(double width) => MaterialApp(
        home: CoverScope(
          source: source,
          child: Scaffold(
            body: Center(
              child: WorkCover(
                work: work(),
                width: width,
                height: width * 10 / 7,
                fallback: const Text('monogram'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(tile(56));
      expect(source.asked, ['tile 160']);
      await tester.pumpWidget(tile(120));
      expect(source.asked, ['tile 160', 'tile 352']);
      await tester.pumpWidget(tile(56));
      expect(
        source.asked,
        hasLength(2),
        reason: 'a smaller tile keeps what it has',
      );
      // gone from the screen: its wait for a picture that never came ends with it
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'faces, stills, boards and anthologies ask for small copies like the shelf; a viewer asks for the original',
    (tester) async {
      final r = (await tester.runAsync(rig))!;
      final source = _Named();
      final people = PairedPeopleDirectory(
        r.controller,
        source,
        folder: Directory('${r.dir.path}/people'),
      );
      people.rememberFaces({'Rick': '0000000000000a01.png'});
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      const none = SizedBox.shrink();
      await tester.pumpWidget(
        MaterialApp(
          home: CoverScope(
            source: source,
            child: PeopleDirectoryScope(
              directory: people,
              child: Scaffold(
                body: ListView(
                  children: [
                    // a portrait in a row, and the same one as the viewer shows it
                    const StoredPicture(
                      name: '0000000000000a02.png',
                      width: 48,
                      height: 48,
                      circle: true,
                    ),
                    const StoredPicture(
                      name: '0000000000000a03.png',
                      fit: BoxFit.contain,
                    ),
                    PersonFace.any(anyName: 'Rick', radius: 20, fallback: none),
                    const FileArt(
                      name: '0000000000000a04.png',
                      width: 40,
                      height: 40,
                      fallback: none,
                    ),
                    const BoardPicture(
                      name: '0000000000000a05.png',
                      width: 56,
                      height: 56,
                      fallback: none,
                    ),
                    const AnthologyCover(
                      name: '0000000000000a06.png',
                      width: 40,
                      height: 60,
                      fallback: none,
                    ),
                    // a poster fills what it is given: a row's thumbnail, here
                    const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SizedBox(
                        width: 120,
                        child: AnthologyPoster(
                          name: '0000000000000a07.png',
                          title: 'Sayings',
                          compact: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(source.asked, {
        '0000000000000a02.png': 'tile 96',
        '0000000000000a03.png': 'original',
        '0000000000000a01.png': 'tile 96',
        '0000000000000a04.png': 'tile 96',
        '0000000000000a05.png': 'tile 128',
        '0000000000000a06.png': 'tile 128',
        '0000000000000a07.png': 'tile 256',
      });
      await tester.pumpWidget(const SizedBox());
    },
  );
}

/// Records what each picture was asked as.
class _Named extends CoverSource {
  final asked = <String, String>{};

  @override
  Future<File?> fileFor(String name) async {
    asked[name] = 'original';
    return null;
  }

  @override
  Future<File?> tileFor(String name, int pixels) async {
    asked[name] = 'tile $pixels';
    return null;
  }

  @override
  Future<String?> upload(Work work, _, _) async => null;
}

class _Recording extends CoverSource {
  final asked = <String>[];

  @override
  Future<File?> fileFor(String name) async {
    asked.add('original');
    return null;
  }

  @override
  Future<File?> tileFor(String name, int pixels) async {
    asked.add('tile $pixels');
    return null;
  }

  @override
  Future<String?> upload(Work work, _, _) async => null;
}

class _NoDetails implements WorkDetailsSource {
  @override
  Future<WorkDetails?> fetch(Work work) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
