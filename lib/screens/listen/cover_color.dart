import 'dart:async';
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
    final stream = NetworkImage(url)
        .resolve(const ImageConfiguration())
        .completer;
    if (stream == null) return fallback;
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
    if (image == null) return fallback;
    // a 32-pixel copy is enough for an average
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      const Rect.fromLTWH(0, 0, 32, 32),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final small = await recorder.endRecording().toImage(32, 32);
    final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return fallback;
    return ofPixels(data.buffer.asUint8List());
  }
}
