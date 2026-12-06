/// Putting a picture in the frame it will be shown in: the arithmetic of the website's frame editor
/// (`frames.js`) and the drawing that makes the file. A person or a character is a circle, stored as its square, so
/// the editor dims what the circle will cut and the file keeps the whole square.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A face's frame: a square, shown as a circle, written at most this many pixels across.
const double faceRatio = 1;
const int faceWidth = 1000;

/// The share of the picture a frame of [ratio] cannot show when the picture covers it.
double lostShare(num w, num h, double ratio) {
  if (w <= 0 || h <= 0) return 0;
  final r = w / h;
  return 1 - (r < ratio ? r : ratio) / (r > ratio ? r : ratio);
}

/// Two per cent is where it stops being worth opening an editor for.
const double frameSlack = 0.02;

bool needsFrame(num w, num h, {double ratio = faceRatio}) =>
    lostShare(w, h, ratio) > frameSlack;

/// The picture's width as a share of the frame's width ([size]), and where its centre sits, as offsets from the
/// frame's centre in frame widths. Resolution-free, so the preview and the saved file place it alike.
class Placement {
  const Placement(this.size, this.x, this.y);
  final double size, x, y;

  Placement copyWith({double? size, double? x, double? y}) =>
      Placement(size ?? this.size, x ?? this.x, y ?? this.y);

  bool near(Placement o) =>
      (size - o.size).abs() < 1e-6 &&
      (x - o.x).abs() < 1e-6 &&
      (y - o.y).abs() < 1e-6;
}

/// `cover` is the smallest size with no gap in the frame; `contain` the largest with the whole picture inside it.
({double cover, double contain}) sizes(
  num iw,
  num ih, {
  double ratio = faceRatio,
}) {
  final fit = (1 / ratio) * (iw / ih);
  return (cover: fit > 1 ? fit : 1, contain: fit < 1 ? fit : 1);
}

Placement startPlacement(num iw, num ih, {double ratio = faceRatio}) =>
    Placement(sizes(iw, ih, ratio: ratio).cover, 0, 0);

/// Keeps the picture from being dragged off the frame: where it is larger than the frame its edges stay outside the
/// frame's, and where it is smaller they stay inside.
Placement clampPlacement(
  Placement p,
  num iw,
  num ih, {
  double ratio = faceRatio,
}) {
  final s = sizes(iw, ih, ratio: ratio);
  final size = p.size.clamp(s.contain, s.cover * 4).toDouble();
  final h = size * ih / iw;
  final lx = (size - 1).abs() / 2;
  final ly = (h - 1 / ratio).abs() / 2;
  return Placement(
    size,
    p.x.clamp(-lx, lx).toDouble(),
    p.y.clamp(-ly, ly).toDouble(),
  );
}

/// The colour of the picture's own edges, for a gap: the sides' (left and right columns) and the ends' (top and
/// bottom rows), each null when nothing there is opaque.
class Edges {
  const Edges(this.sides, this.ends);
  final ui.Color? sides, ends;

  static const none = Edges(null, null);
}

const ui.Color _neutral = ui.Color(0xFF808080);

/// Which edge colour fills this placement's gap: the sides' when the picture is narrower than the frame, the ends'
/// when it is shorter, their mean when both.
ui.Color fillFor(
  Placement p,
  num iw,
  num ih,
  Edges edges, {
  double ratio = faceRatio,
}) {
  final gapX = p.size < 1 - 1e-6;
  final gapY = p.size * ih / iw < 1 / ratio - 1e-6;
  final pick = gapX && !gapY
      ? [edges.sides]
      : gapY && !gapX
      ? [edges.ends]
      : [edges.sides, edges.ends];
  final have = [for (final c in pick) ?c];
  if (have.isEmpty) return _neutral;
  int mean(int Function(ui.Color) f) =>
      (have.fold<int>(0, (s, c) => s + f(c)) / have.length).round();
  return ui.Color.fromARGB(
    255,
    mean((c) => (c.r * 255).round()),
    mean((c) => (c.g * 255).round()),
    mean((c) => (c.b * 255).round()),
  );
}

/// Reads [bytes] as a picture; null when it is not one this phone can draw.
Future<ui.Image?> decodePicture(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    final img = frame.image;
    return img.width > 0 && img.height > 0 ? img : null;
  } on Object {
    return null;
  }
}

/// The picture's own edge colours, sampled from a 32 x 32 copy of it.
Future<Edges> edgeColours(ui.Image img) async {
  const n = 32;
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawImageRect(
    img,
    ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, n.toDouble(), n.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final small = await rec.endRecording().toImage(n, n);
  final data = await small.toByteData();
  small.dispose();
  if (data == null) return Edges.none;
  ui.Color? mean(Iterable<(int, int)> cells) {
    var r = 0, g = 0, b = 0, k = 0;
    for (final (x, y) in cells) {
      final i = (y * n + x) * 4;
      if (data.getUint8(i + 3) < 64) continue;
      r += data.getUint8(i);
      g += data.getUint8(i + 1);
      b += data.getUint8(i + 2);
      k++;
    }
    return k == 0
        ? null
        : ui.Color.fromARGB(
            255,
            (r / k).round(),
            (g / k).round(),
            (b / k).round(),
          );
  }

  return Edges(
    mean([
      for (var i = 0; i < n; i++) ...[(0, i), (n - 1, i)],
    ]),
    mean([
      for (var i = 0; i < n; i++) ...[(i, 0), (i, n - 1)],
    ]),
  );
}

/// Draws the framed picture [width] pixels across. The same drawing is the preview the reader drags and the file
/// that is kept, so what they see is what is stored.
void paintFrame(
  ui.Canvas canvas,
  ui.Image img,
  Placement p,
  Edges edges,
  double width, {
  double ratio = faceRatio,
}) {
  final h = width / ratio;
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width, h),
    ui.Paint()..color = fillFor(p, img.width, img.height, edges, ratio: ratio),
  );
  final dw = p.size * width;
  final dh = dw * img.height / img.width;
  canvas.drawImageRect(
    img,
    ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    ui.Rect.fromLTWH(
      width / 2 + p.x * width - dw / 2,
      h / 2 + p.y * width - dh / 2,
      dw,
      dh,
    ),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
}

/// The framed picture as a PNG, never wider than the picture's own pixels allow (a small picture is not scaled up to
/// look big) nor than [faceWidth].
Future<Uint8List?> renderFramePng(
  ui.Image img,
  Placement p,
  Edges edges, {
  double ratio = faceRatio,
  int maxWidth = faceWidth,
}) async {
  final width = (img.width / p.size).round().clamp(1, maxWidth);
  final rec = ui.PictureRecorder();
  paintFrame(ui.Canvas(rec), img, p, edges, width.toDouble(), ratio: ratio);
  final out = await rec.endRecording().toImage(width, (width / ratio).round());
  final png = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  return png?.buffer.asUint8List();
}
