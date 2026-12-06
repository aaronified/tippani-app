import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/capture/photo_source.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/people/framing.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

// The pure half knows the arithmetic: where a picture sits in a circle's square. The rest only presses buttons.

/// A name the phone's cover cache accepts: sixteen hex digits and an extension.
const _kept = '0123456789abcdef.png';

Future<Uint8List> _picture(int w, int h) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF3366CC),
  );
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class _Phone implements PhotoSource {
  _Phone(this.path);
  final String path;
  @override
  Future<String?> take() async => path;
  @override
  Future<String?> choose() async => path;
}

class _Rig {
  _Rig(this.server, this.directory, this.service, this.console);
  final FakeServer server;
  final PairedPeopleDirectory directory;
  final PairedPeopleService service;
  final PairedPeopleConsole console;
}

Future<_Rig> _rig({required Uint8List kept}) async {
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
  final dir = await Directory.systemTemp.createTemp('tippani_frame');
  addTearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // a picture file may still be open on Windows
    }
  });
  server.people['author'] = [
    {'id': 3, 'name': 'Herman Melville', 'image_path': _kept},
  ];
  server.characterRows.add({'id': 7, 'name': 'Ishmael', 'image_path': _kept});
  server.covers[_kept] = kept;
  server.personDetails[3] = {
    'id': 3,
    'name': 'Herman Melville',
    'kinds': ['author'],
    'sort_name': 'Melville, Herman',
    'image_path': _kept,
    'signature_path': '',
    'aliases': <String>[],
    'credits': [],
    'roles': [],
    'lines': [],
  };
  server.characterDetails[7] = {
    'id': 7,
    'name': 'Ishmael',
    'image_path': _kept,
    'aliases': <String>[],
    'appearances': [],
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

/// Presses a tool pill at the foot of the page, scrolling to it first as a reader would.
Future<void> _openMenu(WidgetTester tester, String item) async {
  await tester.ensureVisible(find.text(item));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

/// A wide picture waits on the phone; the kept one is [kept].
Future<(_Rig, String)> _open(
  WidgetTester tester, {
  required bool person,
  required ({int w, int h}) chosen,
  ({int w, int h}) kept = (w: 400, h: 100),
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final made = (await tester.runAsync(() async {
    final r = await _rig(kept: await _picture(kept.w, kept.h));
    final file = File(
      '${(await Directory.systemTemp.createTemp('pick')).path}/me.png',
    );
    await file.writeAsBytes(await _picture(chosen.w, chosen.h));
    return (r, file.path);
  }))!;
  final (r, path) = made;
  await tester.pumpWidget(
    _app(
      r,
      person
          ? PersonScreen(
              id: 3,
              name: 'Herman Melville',
              onFilter: (_) {},
              photos: _Phone(path),
            )
          : CharacterScreen(
              id: 7,
              name: 'Ishmael',
              onFilter: (_) {},
              photos: _Phone(path),
            ),
    ),
  );
  await _settle(tester);
  return (r, path);
}

Future<void> _fromPhone(WidgetTester tester, String menu) async {
  await _openMenu(tester, menu);
  await tester.tap(find.text('From this phone'));
  await tester.pumpAndSettle();
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('where a picture sits in a circle\'s square', () {
    test('a square picture needs no frame, a wide one does', () {
      expect(needsFrame(500, 500), isFalse);
      expect(needsFrame(505, 500), isFalse, reason: 'two per cent is slack');
      expect(needsFrame(400, 100), isTrue);
      expect(needsFrame(100, 400), isTrue);
    });

    test(
      'filling the frame starts at the short side, fitting at the whole',
      () {
        final s = sizes(400, 100);
        expect(s.cover, 4);
        expect(s.contain, 1);
        expect(startPlacement(400, 100).size, 4);
        final tall = sizes(100, 400);
        expect(tall.cover, 1);
        expect(tall.contain, 0.25);
      },
    );

    test('a drag cannot take the picture off the frame', () {
      final p = clampPlacement(const Placement(4, 9, 9), 400, 100);
      expect(p.x, 1.5, reason: '(4 - 1) / 2 frames either way');
      expect(p.y, 0, reason: 'the picture is exactly one frame tall');
      final zoomedOut = clampPlacement(const Placement(0.1, 0, 0), 400, 100);
      expect(zoomedOut.size, 1, reason: 'no smaller than the whole picture');
      final zoomedIn = clampPlacement(const Placement(99, 0, 0), 400, 100);
      expect(zoomedIn.size, 16, reason: 'four times the fill, no more');
    });
  });

  group('a portrait picked from the phone', () {
    testWidgets('a wide one opens the frame and goes up as the framed square', (
      tester,
    ) async {
      final (r, _) = await _open(
        tester,
        person: true,
        chosen: (w: 400, h: 100),
      );
      await _fromPhone(tester, 'Choose a portrait');
      expect(find.byKey(const ValueKey('frame-stage')), findsOneWidget);
      await tester.tap(find.byTooltip('Use this framing'));
      await _settle(tester);
      expect(r.server.pictureUploads, hasLength(1));
      expect(r.server.pictureUploads.single.$1, '/people/id/3/portrait');
      expect(r.server.pictureUploads.single.$2, 'portrait.png');
    });

    testWidgets('backing out of the frame uploads nothing', (tester) async {
      final (r, _) = await _open(
        tester,
        person: true,
        chosen: (w: 400, h: 100),
      );
      await _fromPhone(tester, 'Choose a portrait');
      await tester.tap(find.byTooltip('Cancel'));
      await _settle(tester);
      expect(r.server.pictureUploads, isEmpty);
    });

    testWidgets('a square one goes up as it was chosen, with no frame', (
      tester,
    ) async {
      final (r, _) = await _open(
        tester,
        person: true,
        chosen: (w: 300, h: 300),
      );
      await _fromPhone(tester, 'Choose a portrait');
      expect(find.byKey(const ValueKey('frame-stage')), findsNothing);
      expect(r.server.pictureUploads.single.$2, 'me.png');
    });
  });

  group('a portrait already kept', () {
    testWidgets('Reframe opens it and keeps the new framing', (tester) async {
      final (r, _) = await _open(
        tester,
        person: true,
        chosen: (w: 300, h: 300),
      );
      await _openMenu(tester, 'Reframe');
      await _settle(tester);
      expect(find.byKey(const ValueKey('frame-stage')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('frame-fit')));
      await tester.pump();
      await tester.tap(find.byTooltip('Use this framing'));
      await _settle(tester);
      expect(r.server.pictureUploads.single.$1, '/people/id/3/portrait');
      expect(r.server.pictureUploads.single.$2, 'portrait.png');
    });

    testWidgets('left where it was, Reframe keeps nothing', (tester) async {
      final (r, _) = await _open(
        tester,
        person: true,
        chosen: (w: 300, h: 300),
      );
      await _openMenu(tester, 'Reframe');
      await _settle(tester);
      await tester.tap(find.byTooltip('Use this framing'));
      await _settle(tester);
      expect(r.server.pictureUploads, isEmpty);
    });
  });

  group('a character\'s picture', () {
    testWidgets('a wide one picked from the phone is framed first', (
      tester,
    ) async {
      final (r, _) = await _open(
        tester,
        person: false,
        chosen: (w: 400, h: 100),
      );
      await _fromPhone(tester, 'Choose a picture');
      expect(find.byKey(const ValueKey('frame-stage')), findsOneWidget);
      await tester.tap(find.byTooltip('Use this framing'));
      await _settle(tester);
      expect(r.server.pictureUploads.single.$1, '/characters/7/image/upload');
      expect(r.server.pictureUploads.single.$2, 'character.png');
    });

    testWidgets('Reframe moves the kept picture', (tester) async {
      final (r, _) = await _open(
        tester,
        person: false,
        chosen: (w: 300, h: 300),
      );
      await _openMenu(tester, 'Reframe');
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('frame-fit')));
      await tester.pump();
      await tester.tap(find.byTooltip('Use this framing'));
      await _settle(tester);
      expect(r.server.pictureUploads.single.$2, 'character.png');
    });
  });
}
