import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/tabler.dart';

/// Looks at the pixels: an icon is a letter in an icon font, and a text engine draws nothing for a code point it
/// treats as invisible (the variation selectors), whatever glyph the font keeps there. The microphone on Say a
/// quote's Start speaking button sat at U+FE0F and the button showed an empty space beside its label.
Future<int> _ink(WidgetTester tester, IconData icon) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: Icon(icon, size: 48, color: const Color(0xFF000000)),
          ),
        ),
      ),
    ),
  );
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  var dark = 0;
  for (var i = 0; i < bytes!.length; i += 4) {
    if (bytes[i] < 128) dark++;
  }
  return dark;
}

Future<void> _load(String family, String path) async {
  final data = ByteData.sublistView(File(path).readAsBytesSync());
  await (FontLoader(family)..addFont(Future.value(data))).load();
}

void main() {
  setUpAll(() async {
    await _load('Tabler', 'assets/fonts/tabler/Tabler.ttf');
    await _load('TablerFilled', 'assets/fonts/tabler/TablerFilled.ttf');
  });

  const filled = {
    'microphone (Start speaking)': Ti.microphoneFilled,
    'stop': Ti.playerStopFilled,
    'play': Ti.playerPlayFilled,
    'pause': Ti.playerPauseFilled,
    'bookmark': Ti.bookmarkFilled,
    'heart': Ti.heartFilled,
    'home': Ti.homeFilled,
    'settings': Ti.settingsFilled,
    'star': Ti.starFilled,
    'half star': Ti.starHalfFilled,
    'tick in a circle': Ti.circleCheckFilled,
  };
  for (final e in filled.entries) {
    testWidgets('the filled ${e.key} icon is drawn', (tester) async {
      expect(await _ink(tester, e.value), greaterThan(50), reason: e.key);
    });
  }

  testWidgets('the outline microphone is drawn', (tester) async {
    expect(await _ink(tester, Ti.microphone), greaterThan(50));
  });
}
