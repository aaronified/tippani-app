// The frames of the README's animated screenshots, taken from the real screens at phone size, in the app's own fonts,
// from a seeded library of public-domain works, so they can be taken again whenever the interface changes. Not part of
// a normal run:
//
//   TIPPANI_SCREENSHOTS=1 flutter test test/screenshots_test.dart
//
// The PNGs are written to build/frames/<name>/; tools/readme_media/make.mjs dresses them in a phone and joins them into
// docs/screenshots/*.gif. The works wear public-domain covers and posters kept in test/fixtures/covers/
// (support/demo_library.dart), and Android's status bar and gesture handle are drawn over each screen
// (support/system_bars.dart), since a widget test has neither.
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
import 'package:tippani/settings/settings_store.dart';

import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import 'support/demo_library.dart';
import 'support/fake_abs.dart';
import 'support/fake_listen.dart';
import 'support/fake_tippani.dart';
import 'support/memory_library.dart';
import 'support/system_bars.dart';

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
    // a cover is a file: each is read and decoded in real time, then drawn on the next frame
    for (var i = 0; i < 8; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump();
    }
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

  // A phone's screen with Android's bars on it: the app is told how much of the top and the bottom they take, and
  // SystemBars draws them there.
  void phoneView(WidgetTester t, [Size size = phone]) {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    const bars = FakeViewPadding(
      top: systemBarTop * 2,
      bottom: systemBarBottom * 2,
    );
    t.view.padding = bars;
    t.view.viewPadding = bars;
    addTearDown(t.view.reset);
  }

  Future<void> boot(WidgetTester t, [Size size = phone]) async {
    phoneView(t, size);
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final controller = AppController(store);
    await controller.load();
    lib = MemoryLibrary();
    await seedDemoLibrary(lib);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: SystemBars(
          child: TippaniApp(
            controller: controller,
            harness: Harness.fake(
              store,
              controller: controller,
              library: lib,
              covers: DemoCovers(),
            ),
          ),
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
    // the books, then the next page along: the films
    for (var i = 0; i < 9; i++) {
      await frame(t, 'library');
      await t.dragFrom(const Offset(206, 500), const Offset(0, -150));
      await t.pumpAndSettle();
    }
    // the arrow at the right of the page's title
    await t.tapAt(const Offset(380, 64));
    await t.pumpAndSettle();
    for (var i = 0; i < 9; i++) {
      await frame(t, 'library');
      await t.dragFrom(const Offset(206, 500), const Offset(0, -150));
      await t.pumpAndSettle();
    }
  }, skip: skip != null);

  // The README's first picture is a photograph of a phone in a hand, with this on its screen: one still of the
  // library part-way down, at the shape of that phone's screen (two to one, near enough).
  testWidgets('frames: the hero still', (t) async {
    await dark(t);
    await boot(t, const Size(412, 806));
    await t.tap(find.text('Boards'));
    await t.pumpAndSettle();
    for (var i = 0; i < 8; i++) {
      await t.dragFrom(const Offset(206, 500), const Offset(0, -150));
      await t.pumpAndSettle();
    }
    n = 0;
    await frame(t, 'hero');
  }, skip: skip != null);

  testWidgets('frames: a work\'s quotes scroll', (t) async {
    await dark(t);
    await boot(t);
    await t.tap(find.text('Boards'));
    await t.pumpAndSettle();
    await t.tap(find.text('A Tale of Two Cities').first);
    await t.pumpAndSettle();
    n = 0;
    // the work's own page first, long enough to be seen
    for (var i = 0; i < 3; i++) {
      await frame(t, 'quotes');
    }
    await t.tap(find.textContaining('Read '));
    await t.pumpAndSettle();
    for (var i = 0; i < 11; i++) {
      await frame(t, 'quotes');
      await t.dragFrom(const Offset(206, 500), const Offset(0, -170));
      await t.pumpAndSettle();
    }
  }, skip: skip != null);

  testWidgets('frames: the player plays', (t) async {
    await dark(t);
    phoneView(t);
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
        child: SystemBars(
          child: L10nScope(
            l10n: L10n(deviceLanguage: 'en'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                brightness: Brightness.dark,
                fontFamily: 'Inter',
              ),
              home: PlayerScreen(kit: kit),
            ),
          ),
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    // the player reads a file: address from disk
    final cover = File('$demoCoverFolder/dracula-audiobook.jpg').absolute.uri
        .toString();
    n = 0;
    for (var i = 0; i < 12; i++) {
      backend.push({
        ...snapshotOf(position: 30.5 + i * 55, chapterIndex: i < 11 ? 0 : 1),
        'title': 'Dracula',
        'author': 'Bram Stoker',
        'chapters': [
          {'title': 'Chapter 1', 'start': 0.0, 'end': 600.5},
          {'title': 'Chapter 2', 'start': 600.5, 'end': 1147.6},
        ],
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
