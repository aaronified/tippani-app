// A cover on a shelf of thousands: decoded at the size it is shown, drawn from the phone at once when it is there,
// fetched a few at a time when it is not, and tried again while its tile is on the screen when the server failed.
//
// This file knows Flutter's `RawImage` and `ImageFiltered`, the widgets a picture and a live blur are drawn with,
// because the decoded size of a picture and whether a blur is redone every frame are what is measured, and neither is
// on the screen to read. The look itself is read back as pixels.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/poster.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';

const _name = '0123456789abcdef.png';

Work _work({String cover = _name}) => Work(
  id: 1,
  kind: WorkKind.book,
  title: 'Walden',
  creator: '',
  year: null,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  cover: cover,
);

/// A PNG [w] by [h], its top half [top] and its bottom half [bottom].
Future<Uint8List> _png(int w, int h, Color top, Color bottom) async {
  final r = ui.PictureRecorder();
  Canvas(r)
    ..drawRect(Rect.fromLTWH(0, 0, w / 1, h / 2), Paint()..color = top)
    ..drawRect(Rect.fromLTWH(0, h / 2, w / 1, h / 2), Paint()..color = bottom);
  final img = await r.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class _Source extends CoverSource {
  _Source(this.answers);

  /// What each ask answers, in turn; the last is repeated.
  final List<File?> answers;
  int asks = 0;

  @override
  Future<File?> fileFor(String name) async =>
      answers[(asks++).clamp(0, answers.length - 1)];

  @override
  Future<String?> upload(Work work, _, _) async => null;
}

Widget _app(Widget child, CoverSource? source) => MaterialApp(
  home: CoverScope(
    source: source,
    child: Scaffold(body: Center(child: child)),
  ),
);

/// Lets the real file reads and the decoder run until [done], pumping frames between.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(done(), isTrue, reason: 'the picture was drawn');
}

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('tippani_cover_drawing');
    BandedPosters.clear();
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // a picture still open: the temp folder is cleared later
      }
    });
  });

  Future<File> picture(
    WidgetTester tester,
    int w,
    int h,
    Color a,
    Color b,
  ) async {
    final bytes = (await tester.runAsync(() => _png(w, h, a, b)))!;
    return File('${dir.path}/${w}x$h.png')..writeAsBytesSync(bytes);
  }

  testWidgets('a large cover is decoded at the size of its tile', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // taller than the tile: drawn cropped to fill it
    final file = await picture(tester, 900, 1800, Colors.teal, Colors.teal);
    await tester.pumpWidget(
      _app(
        WorkCover(
          work: _work(),
          width: 56,
          height: 80,
          fallback: const Text('none'),
        ),
        _Source([file]),
      ),
    );
    final drawn = find.byType(RawImage);
    await _until(
      tester,
      () => tester.widgetList<RawImage>(drawn).any((r) => r.image != null),
    );
    final image = tester.widget<RawImage>(drawn).image!;
    expect(
      image.width,
      128,
      reason: '56 wide at 2x is 112, to the next step of 32; not 900',
    );
    expect(image.height, 256);
  });

  testWidgets(
    'a square cover is drawn once with its blurred mirrored bands, at the tile size, with no live blur',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final file = await picture(
        tester,
        600,
        600,
        const Color(0xFFFF0000),
        const Color(0xFF0000FF),
      );
      await tester.pumpWidget(
        _app(
          WorkCover(
            work: _work(),
            width: 56,
            height: 80,
            fallback: const Text('none'),
          ),
          _Source([file]),
        ),
      );
      final drawn = find.byType(RawImage);
      await _until(
        tester,
        () => tester
            .widgetList<RawImage>(drawn)
            .any((r) => r.image != null && r.image!.height > r.image!.width),
      );
      expect(find.byType(ImageFiltered), findsNothing);
      final poster = tester.widget<RawImage>(drawn).image!;
      // the tile's own pixels (56 x 80 at 2x, the width to the next step of 32), not the 600 square it came as
      expect(poster.width, 128);
      expect(poster.height / poster.width, closeTo(80 / 56, 0.02));
      final width = poster.width, height = poster.height;
      final band = (height - width) ~/ 2;
      final px = (await tester.runAsync(() async {
        final d = await poster.toByteData(format: ui.ImageByteFormat.rawRgba);
        return d!.buffer.asUint8List();
      }))!;
      (int, int, int) at(int x, int y) {
        final i = (y * width + x) * 4;
        return (px[i], px[i + 1], px[i + 2]);
      }

      // the picture is square in the middle, with a band above and below it: the top band mirrors the red top, the
      // bottom band the blue bottom
      final (tr, _, tb) = at(width ~/ 2, band ~/ 4);
      final (br, _, bb) = at(width ~/ 2, height - 1 - band ~/ 4);
      expect(tr, greaterThan(tb), reason: 'top band is red: $tr $tb');
      expect(bb, greaterThan(br), reason: 'bottom band is blue: $br $bb');
      final (mr, _, mb) = at(
        width ~/ 2,
        band + width ~/ 4,
      ); // the picture, sharp
      expect(mr, greaterThan(200));
      expect(mb, lessThan(40));

      // a second tile of the same cover and size reuses the drawing
      await tester.pumpWidget(
        _app(
          Row(
            children: [
              for (var i = 0; i < 2; i++)
                WorkCover(
                  work: _work(),
                  width: 56,
                  height: 80,
                  fallback: const Text('none'),
                ),
            ],
          ),
          _Source([file]),
        ),
      );
      await _until(
        tester,
        () =>
            tester
                .widgetList<RawImage>(drawn)
                .where((r) => r.image?.height == height)
                .length ==
            2,
      );
      final both = tester.widgetList<RawImage>(drawn).toList();
      expect(both[0].image!.isCloneOf(both[1].image!), isTrue);
    },
  );

  testWidgets(
    'a cover whose frame squeezes is not decoded again on every frame',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final file = await picture(tester, 900, 1800, Colors.teal, Colors.teal);
      final source = _Source([file]);
      Widget at(double w) => _app(
        WorkCover(
          work: _work(),
          width: w,
          height: w * 1.4,
          fallback: const Text('none'),
        ),
        source,
      );
      await tester.pumpWidget(at(72));
      final drawn = find.byType(RawImage);
      await _until(
        tester,
        () => tester.widgetList<RawImage>(drawn).any((r) => r.image != null),
      );
      final first = tester.widget<RawImage>(drawn).image!;
      // the work popup's cover, shrinking from 72 to 40 as the page scrolls
      for (var w = 72.0; w >= 40; w -= 2) {
        await tester.pumpWidget(at(w));
        final now = tester.widget<RawImage>(drawn).image;
        expect(now, isNotNull, reason: 'still drawn at $w');
        expect(now!.isCloneOf(first), isTrue, reason: 'the same picture at $w');
      }
      // given time to decode anything it asked for, it still shows the first picture: it asked for none
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(tester.widget<RawImage>(drawn).image!.width, first.width);
    },
  );

  testWidgets(
    'a cover that could not be had is tried again while its tile is on the screen',
    (tester) async {
      final file = await picture(tester, 40, 60, Colors.teal, Colors.teal);
      final source = _Source([null, file]);
      await tester.pumpWidget(
        _app(WorkCover(work: _work(), fallback: const Text('none')), source),
      );
      await tester.pump();
      expect(find.text('none'), findsOneWidget);
      await tester.pump(CoverCache.retryAfter + const Duration(seconds: 1));
      await tester.pump();
      expect(source.asks, 2);
      expect(find.text('none'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    },
  );

  group('the cache', () {
    late FakeServer server;
    late CoverCache cache;
    final gates = <String, Completer<void>>{};
    final reads = <String>[];
    var open = 0, most = 0;

    Future<void> rig() async {
      gates.clear();
      reads.clear();
      open = most = 0;
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      server = FakeServer();
      // the server's cover route, held open until the test lets each one answer
      final client = MockClient((r) async {
        final m = RegExp(r'/covers/([^/]+)$').firstMatch(r.url.path);
        if (m == null) return server.handle(r);
        reads.add(m[1]!);
        open++;
        if (open > most) most = open;
        await (gates[m[1]!] ??= Completer<void>()).future;
        open--;
        return server.handle(r);
      });
      final controller = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: (base, token) =>
            ApiClient(base: base, token: token, client: client),
      );
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
      reads.clear();
      cache = CoverCache(controller, folder: Directory('${dir.path}/covers'));
    }

    String n(int i) => '${i.toRadixString(16).padLeft(16, '0')}.png';

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 30));

    test('fetches a few at a time, the most recently asked first, and skips what nobody waits for', () async {
      await rig();
      final png = await _png(4, 4, Colors.red, Colors.red);
      for (var i = 0; i < 12; i++) {
        server.covers[n(i)] = png;
      }
      // a screenful of tiles asks at once; then the reader scrolls, and eight more ask one after another
      final got = [for (var i = 0; i < 4; i++) cache.fileFor(n(i))];
      for (var i = 0; i < 100 && reads.length < 4; i++) {
        await settle();
      }
      for (var i = 4; i < 12; i++) {
        got.add(cache.fileFor(n(i)));
        await settle();
      }
      expect(reads.toSet(), {for (var i = 0; i < 4; i++) n(i)});
      expect(reads, hasLength(4), reason: 'four at once, the rest wait');
      expect(most, CoverCache.maxFetches);
      // the tiles for 4 to 7 scrolled away before their turn
      for (var i = 4; i < 8; i++) {
        cache.unwanted(n(i));
      }
      gates[n(0)]!.complete();
      for (var i = 0; i < 100 && reads.length < 5; i++) {
        await settle();
      }
      expect(reads.last, n(11), reason: 'the newest ask goes next');
      for (var i = 0; i < 12; i++) {
        final gate = gates[n(i)] ??= Completer<void>();
        if (!gate.isCompleted) gate.complete();
      }
      final files = await Future.wait(got);
      expect(reads.toSet(), {
        for (final i in [0, 1, 2, 3, 8, 9, 10, 11]) n(i),
      });
      expect(most, lessThanOrEqualTo(CoverCache.maxFetches));
      for (var i = 4; i < 8; i++) {
        expect(files[i], isNull, reason: 'nobody was waiting for ${n(i)}');
      }
      // asked again later, it is fetched
      final again = cache.fileFor(n(5));
      await settle();
      if (!gates[n(5)]!.isCompleted) gates[n(5)]!.complete();
      expect(await again, isNotNull);
    });

    testWidgets(
      'a cover on the phone is drawn in the first frame of its tile, never its monogram first',
      (tester) async {
        await tester.runAsync(rig);
        server.covers[_name] = (await tester.runAsync(
          () => _png(4, 6, Colors.red, Colors.red),
        ))!;
        final first = await tester.runAsync(() async {
          final asked = cache.fileFor(_name);
          while (!gates.containsKey(_name)) {
            await settle();
          }
          gates[_name]!.complete();
          return asked;
        });
        expect(first, isNotNull);

        // a tile scrolled into view, built once: no pump for anything to arrive
        await tester.pumpWidget(
          _app(
            WorkCover(work: _work(), fallback: const Text('monogram')),
            cache,
          ),
        );
        expect(find.text('monogram'), findsNothing);
        expect(find.byType(Image), findsOneWidget);
        expect(reads, [_name], reason: 'and it was not fetched again');
      },
    );
  });
}
