import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_platform.dart';
import 'package:tippani/reader/reader_style.dart';
import 'package:tippani/speech/speaker.dart';

// A reader taps the page. It knows where on the screen the tap lands (x, y of a 400 by 800 page, the shape the page
// reports) and what happens: the page turns the way the chosen zones say, or the bars come and go.

class _Link implements EngineLink {
  final calls = <String>[];
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async =>
      calls.add(fn);
}

class _Silent implements Speaker {
  @override
  Future<bool> speak(String text, String language) async => true;
  @override
  Future<void> stop() async {}
  @override
  Future<List<SpeechVoice>> voices() async => const [];
}

class _Phone implements ReaderPlatform {
  final awake = <bool>[];
  @override
  Future<bool> translate(String text) async => true;
  @override
  Future<void> keepAwake(bool on) async => awake.add(on);
}

Future<(ReaderController, _Link, _Phone)> _reader(ReaderStyle style) async {
  SharedPreferences.setMockInitialValues({'reader.style': style.encode()});
  final link = _Link();
  final phone = _Phone();
  final memory = ReaderMemory(await SharedPreferences.getInstance());
  final c = ReaderController(
    link: link,
    memory: memory,
    bookKey: '1/EPUB',
    speaker: _Silent(),
    platform: phone,
  );
  await c.setStyle(style);
  link.calls.clear();
  c.onMessage(jsonEncode({'type': 'ready', 'title': 'Harbour Lamps'}));
  return (c, link, phone);
}

void tap(ReaderController c, double x, double y) => c.onMessage(
  jsonEncode({'type': 'tap', 'x': x, 'y': y, 'width': 400, 'height': 800}),
);

void main() {
  test('by default the right side goes forward, the left back, the middle shows the bars', () async {
    final (c, link, _) = await _reader(const ReaderStyle());
    tap(c, 380, 400);
    tap(c, 20, 400);
    final bars = c.chrome;
    tap(c, 200, 400);
    expect(link.calls, ['goRight', 'goLeft']);
    expect(c.chrome, !bars);
  });

  test('reversed zones swap the sides', () async {
    final (c, link, _) = await _reader(const ReaderStyle(tapZones: 'reversed'));
    tap(c, 380, 400);
    tap(c, 20, 400);
    expect(link.calls, ['goLeft', 'goRight']);
  });

  test(
    'top and bottom zones turn by the height of the tap, not its side',
    () async {
      final (c, link, _) = await _reader(const ReaderStyle(tapZones: 'tb'));
      tap(c, 380, 780);
      tap(c, 20, 20);
      tap(c, 20, 400);
      expect(link.calls, ['next', 'prev']);
    },
  );

  test('keeping the screen on follows the setting', () async {
    final (c, _, phone) = await _reader(const ReaderStyle(keepAwake: false));
    expect(phone.awake.last, isFalse);
    await c.setStyle(const ReaderStyle());
    expect(phone.awake.last, isTrue);
  });

  test('the zones and the weight survive being saved and read back', () {
    final back = ReaderStyle.decode(
      const ReaderStyle(tapZones: 'tb', bold: true).encode(),
    );
    expect(back.tapZones, 'tb');
    expect(back.bold, isTrue);
    expect(ReaderStyle.decode('{"tapZones":"diagonal"}').tapZones, 'lr');
  });
}
