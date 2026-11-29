import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/listen/cover_color.dart';

Uint8List px(List<List<int>> rgba) =>
    Uint8List.fromList([for (final p in rgba) ...p]);

void main() {
  group('the cover colour behind the player', () {
    test('one colour is itself', () {
      final c = CoverColor.ofPixels(
        px([
          [200, 40, 40, 255],
          [200, 40, 40, 255],
        ]),
      );
      expect(c.color, const Color(0xFFC82828));
    });

    test('a bright patch counts for more than a plain mean', () {
      // a plain mean of 0 and 200 is 100; the square-root-of-squares average is about 141
      final c = CoverColor.ofPixels(
        px([
          [0, 0, 0, 255],
          [200, 200, 200, 255],
        ]),
      );
      expect(c.color.r * 255, closeTo(141, 1));
    });

    test('clear pixels are left out', () {
      final c = CoverColor.ofPixels(
        px([
          [10, 20, 30, 255],
          [255, 255, 255, 0],
        ]),
      );
      expect(c.color, const Color(0xFF0A141E));
    });

    test('light and dark are told apart at brightness 128', () {
      expect(
        CoverColor.ofPixels(
          px([
            [240, 240, 240, 255],
          ]),
        ).isLight,
        isTrue,
      );
      expect(
        CoverColor.ofPixels(
          px([
            [60, 60, 60, 255],
          ]),
        ).isLight,
        isFalse,
      );
    });

    test('a picture with nothing visible gives the app grey', () {
      expect(
        CoverColor.ofPixels(
          px([
            [1, 2, 3, 0],
          ]),
        ).color,
        CoverColor.fallback.color,
      );
    });
  });
}
