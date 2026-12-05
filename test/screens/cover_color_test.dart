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

  group('the tint behind the mini player', () {
    List<int> red = [200, 40, 40, 255], blue = [40, 60, 200, 255];
    List<int> green = [40, 200, 70, 255];

    test('three well-spread hues come out, the commonest first', () {
      final t = PosterTint.ofPixels(
        px([
          for (var i = 0; i < 6; i++) red,
          for (var i = 0; i < 3; i++) blue,
          green,
        ]),
      );
      expect(t.hues.length, 3);
      expect(t.hues.first.hue, closeTo(0, 1));
      expect(t.hues[1].hue, closeTo(231, 2));
      expect(t.hues[2].hue, closeTo(133, 2));
    });

    test('black, white and grey leave nothing, so the fallback is used', () {
      final t = PosterTint.ofPixels(
        px([
          [0, 0, 0, 255],
          [255, 255, 255, 255],
          [128, 128, 128, 255],
        ]),
      );
      expect(t.hues.map((h) => h.hue), [35, 215, 320]);
    });

    test('two near hues are one pick, and the fallback fills the rest', () {
      final t = PosterTint.ofPixels(
        px([
          red,
          [200, 70, 40, 255],
        ]),
      );
      expect(t.hues.length, 3);
      expect(t.hues.first.hue, lessThan(30));
    });

    test('accents are dark and held down in saturation', () {
      for (final c in PosterTint.fallback.accents(light: false)) {
        final hsl = HSLColor.fromColor(c);
        expect(hsl.lightness, closeTo(0.32, 0.01));
        expect(hsl.saturation, lessThanOrEqualTo(0.56));
      }
    });

    test('on a light surface they are light', () {
      for (final c in PosterTint.fallback.accents(light: true)) {
        final hsl = HSLColor.fromColor(c);
        expect(hsl.lightness, closeTo(0.8, 0.01));
        expect(hsl.saturation, lessThanOrEqualTo(0.61));
      }
    });
  });
}
