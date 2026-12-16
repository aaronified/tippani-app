// The frames of the README's animated screenshots, taken from the real screens at phone size, in the app's own fonts,
// from a seeded library of public-domain works, so they can be taken again whenever the interface changes. Not part of
// a normal run:
//
//   TIPPANI_SCREENSHOTS=1 flutter test test/screenshots_test.dart
//
// The PNGs are written to build/frames/<name>/; tools/readme_media/make.mjs dresses them in a phone and joins them into
// docs/screenshots/*.gif. No cover pictures are seeded (the container cannot fetch any), so a work without one wears
// the app's own lettered tile.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show Brightness, MaterialApp, ThemeData;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/library_store.dart';

import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import 'support/fake_abs.dart';
import 'support/fake_listen.dart';
import 'support/fake_tippani.dart';
import 'support/memory_library.dart';

final skip = Platform.environment.containsKey('TIPPANI_SCREENSHOTS')
    ? null
    : 'set TIPPANI_SCREENSHOTS=1 to take the README screenshots';

const phone = Size(412, 860);

Future<ByteData> _bytes(String path) async =>
    ByteData.view((await File(path).readAsBytes()).buffer);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryLibrary lib;

  setUpAll(() async {
    // flutter test draws every font as blocks unless it is loaded by hand
    await (FontLoader(
      'Inter',
    )..addFont(_bytes('assets/fonts/Inter.ttf'))).load();
    await (FontLoader(
      'Tabler',
    )..addFont(_bytes('assets/fonts/tabler/Tabler.ttf'))).load();
    await (FontLoader(
      'TablerFilled',
    )..addFont(_bytes('assets/fonts/tabler/TablerFilled.ttf'))).load();
    await (FontLoader(
      'SourceSerif4',
    )..addFont(_bytes('assets/fonts/SourceSerif4.ttf'))).load();
    for (final (family, file) in [
      ('IBMPlexMono', 'assets/fonts/share/IBMPlexMono-Medium.ttf'),
      ('Newsreader', 'assets/fonts/share/Newsreader.ttf'),
      // the player's times are set in the platform's monospace
      ('monospace', 'assets/fonts/share/IBMPlexMono-Medium.ttf'),
    ]) {
      await (FontLoader(family)..addFont(_bytes(file))).load();
    }
    WidgetsApp.debugAllowBannerOverride = false;
  });

  final key = GlobalKey();

  Future<void> shot(
    WidgetTester t,
    String name, {
    String dir = 'docs/screenshots',
  }) async {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await t.pump();
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final image = (await t.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
    final data = (await t.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.png),
    ))!;
    final file = File('$dir/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(data.buffer.asUint8List());
    // ignore: avoid_print
    print('wrote ${file.path} (${file.lengthSync()} bytes)');
  }

  Future<void> boot(WidgetTester t) async {
    t.view.physicalSize = phone * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final controller = AppController(store);
    await controller.load();
    lib = MemoryLibrary();
    await _seed(lib);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: TippaniApp(
          controller: controller,
          harness: Harness.fake(store, controller: controller, library: lib),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> dark(WidgetTester t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  // Frames of the animated pictures in the README: a still every step of a scroll or of a listen. The README's GIFs are
  // made from them by tools/readme_media (each frame is dressed in a device by the appscreen tool, then joined).
  const frames = 'build/frames';
  var n = 0;
  Future<void> frame(WidgetTester t, String anim) =>
      shot(t, (n++).toString().padLeft(2, '0'), dir: '$frames/$anim');

  testWidgets('frames: the library scrolls', (t) async {
    await dark(t);
    await boot(t);
    await t.tap(find.text('Boards'));
    await t.pumpAndSettle();
    n = 0;
    for (var i = 0; i < 14; i++) {
      await frame(t, 'library');
      await t.drag(find.byType(Scrollable).last, const Offset(0, -150));
      await t.pumpAndSettle();
    }
  }, skip: skip != null);

  testWidgets('frames: a work\'s quotes scroll', (t) async {
    await dark(t);
    await boot(t);
    await t.tap(find.text('Boards'));
    await t.pumpAndSettle();
    await t.tap(find.text('A Tale of Two Cities').first);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Read '));
    await t.pumpAndSettle();
    n = 0;
    for (var i = 0; i < 12; i++) {
      await frame(t, 'quotes');
      await t.dragFrom(const Offset(206, 500), const Offset(0, -170));
      await t.pumpAndSettle();
    }
  }, skip: skip != null);

  testWidgets('frames: the player plays', (t) async {
    await dark(t);
    t.view.physicalSize = phone * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final server = FakeAbs();
    final backend = FakeListenBackend();
    final connected = await connectedAbs(server, account: 'phone');
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    final kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
            home: PlayerScreen(kit: kit),
          ),
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    // a cover drawn here, since no picture can be fetched: the player reads a file: address from disk
    final cover = await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      const w = 600.0, h = 900.0;
      c.drawRect(
        const Rect.fromLTWH(0, 0, w, h),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(w, h), [
            const Color(0xFF2F5D62),
            const Color(0xFF14213D),
          ]),
      );
      final title = TextPainter(
        text: const TextSpan(
          text: 'Sapiens',
          style: TextStyle(
            fontFamily: 'SourceSerif4',
            fontSize: 96,
            fontWeight: FontWeight.w700,
            color: Color(0xFFF1E6D2),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: w - 80);
      title.paint(c, Offset((w - title.width) / 2, 300));
      final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final f = File('build/frames/cover.png')..createSync(recursive: true);
      f.writeAsBytesSync(data!.buffer.asUint8List());
      return f.absolute.uri.toString();
    });
    n = 0;
    for (var i = 0; i < 12; i++) {
      backend.push({
        ...snapshotOf(position: 30.5 + i * 55, chapterIndex: i < 11 ? 0 : 1),
        'coverUrl': cover,
      });
      await t.pump();
      await t.pump();
      // the cover is a file: read it, then draw
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await t.pump();
      await frame(t, 'listen');
    }
  }, skip: skip != null);
}

Future<void> _seed(LibraryStore lib) async {
  final works = <(String, String, int, String, WorkKind)>[
    ('Walden', 'Henry David Thoreau', 1854, 'completed', WorkKind.book),
    ('Pride and Prejudice', 'Jane Austen', 1813, 'reading', WorkKind.book),
    ('Meditations', 'Marcus Aurelius', 180, 'completed', WorkKind.book),
    ('The Idiot', 'Fyodor Dostoyevsky', 1869, 'reading', WorkKind.book),
    ('Les Misérables', 'Victor Hugo', 1862, '', WorkKind.book),
    ('A Tale of Two Cities', 'Charles Dickens', 1859, '', WorkKind.book),
    ('The Odyssey', 'Homer', -700, 'completed', WorkKind.book),
    ('Dracula', 'Bram Stoker', 1897, 'paused', WorkKind.book),
    ('Casablanca', '', 1942, 'completed', WorkKind.film),
    ('The Third Man', '', 1949, '', WorkKind.film),
    ('Emma', 'Jane Austen', 1815, '', WorkKind.book),
    ('Frankenstein', 'Mary Shelley', 1818, 'completed', WorkKind.book),
    ('Moby-Dick', 'Herman Melville', 1851, '', WorkKind.book),
    (
      'Crime and Punishment',
      'Fyodor Dostoevsky',
      1866,
      'reading',
      WorkKind.book,
    ),
    ('Great Expectations', 'Charles Dickens', 1861, '', WorkKind.book),
    ('The Republic', 'Plato', -375, '', WorkKind.book),
    ('The Prince', 'Niccolo Machiavelli', 1532, '', WorkKind.book),
    ('Don Quixote', 'Miguel de Cervantes', 1605, 'paused', WorkKind.book),
    ('Gulliver\'s Travels', 'Jonathan Swift', 1726, '', WorkKind.book),
    ('Middlemarch', 'George Eliot', 1871, '', WorkKind.book),
    ('Ulysses', 'James Joyce', 1922, '', WorkKind.book),
    (
      'The Great Gatsby',
      'F. Scott Fitzgerald',
      1925,
      'completed',
      WorkKind.book,
    ),
  ];
  for (final (title, creator, year, status, kind) in works) {
    final w = await lib.addWork(
      WorkDraft(title: title, creator: creator, year: year, kind: kind),
    );
    if (status.isNotEmpty) {
      await lib.setWorkDetails(w.id, WorkDetails(status: status));
    }
    for (final text in _quotes[title] ?? const <String>[]) {
      await lib.addQuote(QuoteDraft(text: text, workId: w.id));
    }
  }
}

const _quotes = {
  'A Tale of Two Cities': [
    'It was the best of times, it was the worst of times.',
    'It is a far, far better thing that I do, than I have ever done.',
    'There are a few things never reached by storms.',
    'A wonderful fact to reflect upon, that every human creature is constituted to be that profound secret and mystery to every other.',
    'I have been shiningly tried.',
    'Nothing that we do is done in vain.',
    'The wine was red; the stones it stained were darker.',
    'Every through street should be a lane of quiet, and Paris was no different.',
    'I see a beautiful city and a brilliant people rising from this abyss.',
    'Sydney Carton wrote his own ending on the last page of the book.',
    'Whatever is done in this world is done in the light of a thousand small choices.',
    'Hunger was shred into atomies in every farthing porringer of husky chips of potato.',
    'There is a man at the door, and he has not stopped knocking.',
    'The earth was dark with the dust of a long and weary road.',
    'It was the spring of hope, it was the winter of despair.',
  ],
  'Walden': [
    'I went to the woods because I wished to live deliberately.',
    'The mass of men lead lives of quiet desperation.',
    'Simplify, simplify.',
  ],
  'Pride and Prejudice': [
    'It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.',
  ],
  'Meditations': [
    'You have power over your mind, not outside events. Realize this, and you will find strength.',
    'The impediment to action advances action. What stands in the way becomes the way.',
  ],
  'The Idiot': ['Beauty will save the world.'],
  'Casablanca': ['Here is looking at you, kid.', 'We will always have Paris.'],
};
