import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// The average colour of a cover and whether it is light: what the Audiobookshelf app paints behind its player.
/// Pure, so the arithmetic is tested.
class CoverColor {
  const CoverColor(this.color, {required this.isLight});

  /// What the player sits on before a cover has been read: the Audiobookshelf app's own grey.
  static const fallback = CoverColor(Color(0xFF373838), isLight: false);

  final Color color;

  /// True when black marks read better on it than white ones.
  final bool isLight;

  /// The average of [rgba] (four bytes a pixel), as the Audiobookshelf app's colour library does it by default:
  /// the square root of the mean of the squares of each channel, weighted by opacity, so a bright patch counts
  /// for more than a plain mean would give it. A picture with no visible pixel gives [fallback].
  static CoverColor ofPixels(Uint8List rgba) {
    var r = 0.0, g = 0.0, b = 0.0, weight = 0.0;
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3] / 255;
      if (a == 0) continue;
      r += rgba[i] * rgba[i] * a;
      g += rgba[i + 1] * rgba[i + 1] * a;
      b += rgba[i + 2] * rgba[i + 2] * a;
      weight += a;
    }
    if (weight == 0) return fallback;
    final cr = _sqrt(r / weight);
    final cg = _sqrt(g / weight);
    final cb = _sqrt(b / weight);
    // the same "is it dark" test that library uses: brightness below 128 on the 0-255 scale
    final light = (cr * 299 + cg * 587 + cb * 114) / 1000 >= 128;
    return CoverColor(Color.fromARGB(255, cr, cg, cb), isLight: light);
  }

  static int _sqrt(double v) => math.sqrt(v).round().clamp(0, 255);

  /// Reads the picture at [url], small, and returns its average; [fallback] when it cannot be read.
  static Future<CoverColor> ofUrl(String url) async {
    final pixels = await smallPixels(url, 32);
    return pixels == null ? fallback : ofPixels(pixels);
  }

  /// The picture at [url] scaled to [side] pixels square, as RGBA bytes, or null when it cannot be read. A file on
  /// the phone is read from disk; anything else is fetched.
  static Future<Uint8List?> smallPixels(String url, int side) async {
    final uri = Uri.tryParse(url);
    final ImageProvider provider = uri != null && uri.scheme == 'file'
        ? FileImage(File(uri.toFilePath()))
        : NetworkImage(url);
    final stream = provider.resolve(const ImageConfiguration()).completer;
    if (stream == null) return null;
    final done = Completer<ui.Image?>();
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (_, _) {
        if (!done.isCompleted) done.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    final image = await done.future;
    if (image == null) return null;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final small = await recorder.endRecording().toImage(side, side);
    final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data?.buffer.asUint8List();
  }
}

/// Up to three hues from a cover that sit well apart, for the faint colour behind the mini player. Pure, so the
/// choice is tested.
class PosterTint {
  const PosterTint(this.hues);

  /// What a book with too little colour to read gets: amber, blue, rose.
  static const fallback = PosterTint([
    TintHue(35, 0.5),
    TintHue(215, 0.4),
    TintHue(320, 0.35),
  ]);

  final List<TintHue> hues;

  /// One accent a hue, the saturation held down so none of them shouts: dark ones (lightness .32) for a dark
  /// surface, light ones (.80) for a light surface.
  List<Color> accents({required bool light}) => [
    for (final h in hues)
      HSLColor.fromAHSL(
        1,
        h.hue,
        math.min(h.saturation, light ? 0.6 : 0.55),
        light ? 0.8 : 0.32,
      ).toColor(),
  ];

  /// Picks the hues of [rgba] (four bytes a pixel): twelve 30-degree buckets, near-black, near-white and grey
  /// pixels left out, the buckets ranked by the saturation they hold, and each pick at least 40 degrees from the
  /// ones before it. Short of three, the fallback hues fill in.
  static PosterTint ofPixels(Uint8List rgba) {
    final weight = List<double>.filled(12, 0);
    final hueSum = List<double>.filled(12, 0);
    final satSum = List<double>.filled(12, 0);
    final count = List<int>.filled(12, 0);
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final c = HSLColor.fromColor(
        Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]),
      );
      if (c.lightness < 0.1 || c.lightness > 0.94 || c.saturation < 0.2) {
        continue;
      }
      final b = (c.hue / 30).floor() % 12;
      count[b]++;
      weight[b] += c.saturation;
      hueSum[b] += c.hue;
      satSum[b] += c.saturation;
    }
    final order = [
      for (var b = 0; b < 12; b++)
        if (count[b] > 0) b,
    ]..sort((a, b) => weight[b].compareTo(weight[a]));
    final picked = <TintHue>[];
    for (final b in order) {
      if (picked.length == 3) break;
      final hue = hueSum[b] / count[b];
      final apart = picked.every((p) {
        final d = (p.hue - hue).abs();
        return math.min(d, 360 - d) >= 40;
      });
      if (apart) picked.add(TintHue(hue, satSum[b] / count[b]));
    }
    while (picked.length < 3) {
      picked.add(fallback.hues[picked.length]);
    }
    return PosterTint(picked);
  }

  static Future<PosterTint> ofUrl(String url) async {
    final pixels = await CoverColor.smallPixels(url, 48);
    return pixels == null ? fallback : ofPixels(pixels);
  }
}

/// One picked hue (degrees) and the average saturation it had in the cover.
class TintHue {
  const TintHue(this.hue, this.saturation);
  final double hue, saturation;
}
