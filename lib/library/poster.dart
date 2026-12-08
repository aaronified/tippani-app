import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// How tall each of the two bands above and below a picture is when the picture, kept whole and fitted to the width of
/// a [boxW] by [boxH] frame, does not fill it. Zero when the picture is as tall as the frame or taller (it is then
/// cropped to fill, as before), or when its shape is not known.
double posterBand(double aspect, double boxW, double boxH) {
  if (aspect <= 0 || boxW <= 0 || boxH <= 0) return 0;
  final h = boxW / aspect;
  return h >= boxH ? 0 : (boxH - h) / 2;
}

/// The picture in [file] decoded for a frame [width] wide on a screen of [pixelRatio]: as many pixels across as the
/// frame has, rounded up to a step of [posterStep], and no more. A server keeps covers as they were uploaded, often
/// 1500 to 3000 pixels on a side, which is 9 to 36 MB decoded for a tile 56 wide. The width is enough whatever the
/// shape: a picture taller than the frame is fitted to its width and cropped, and a wider one is fitted to its width
/// with bands above and below. The step means a cover whose frame is changing size (the work popup's, squeezing as
/// the page scrolls) is decoded a few times, not once a frame.
ImageProvider posterImage(File file, double width, double pixelRatio) {
  final px = posterPixels(width, pixelRatio);
  return px == null ? FileImage(file) : ResizeImage(FileImage(file), width: px);
}

/// How many pixels across a frame [width] wide is decoded at; null when it has no width to go by.
int? posterPixels(double width, double pixelRatio) {
  if (!width.isFinite || width <= 0) return null;
  final px = (width * pixelRatio).ceil();
  return (px + posterStep - 1) ~/ posterStep * posterStep;
}

/// The step decoded widths are rounded up to.
const posterStep = 32;

/// A cover picture in a frame. A picture taller than the frame fills it, cropped. A wider one, such as the square
/// covers Audiobookshelf keeps, stays whole in the middle, and the band above and the band below are its own top and
/// bottom edges mirrored outward and blurred, so the poster is the frame's shape without cutting the picture.
///
/// The banded poster is drawn once into a picture of the frame's size ([BandedPosters]) and shown from there: three
/// live blurs per square cover, on every frame of a scroll, were most of what a wall of them cost to draw.
class Poster extends StatefulWidget {
  const Poster({
    super.key,
    required this.file,
    required this.width,
    required this.height,
    required this.fallback,
  });

  final File file;
  final double width, height;
  final Widget fallback;

  @override
  State<Poster> createState() => _PosterState();
}

class _PosterState extends State<Poster> {
  ImageProvider? _provider;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double _ratio = 1;

  /// The decoded picture (ours to dispose), and the banded poster made from it (a handle of our own on the cached one).
  ui.Image? _picture;
  ui.Image? _banded;
  double _aspect = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(Poster old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path ||
        old.width != widget.width ||
        old.height != widget.height) {
      _resolve();
    }
  }

  /// The width the picture was decoded at, in pixels.
  int? _decoded;
  String _path = '';

  void _resolve() {
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final want = posterPixels(widget.width, ratio);
    // A frame that shrinks keeps the picture it has: it already has pixels enough.
    final enough =
        _stream != null &&
        _path == widget.file.path &&
        (want == null
            ? _decoded == null
            : _decoded != null && want <= _decoded!);
    if (enough) {
      if (ratio != _ratio) _dropBanded();
      _ratio = ratio;
      return;
    }
    final provider = posterImage(widget.file, widget.width, ratio);
    _decoded = want;
    _path = widget.file.path;
    _unlisten();
    _dropPicture();
    _ratio = ratio;
    _provider = provider;
    _aspect = 0;
    // A picture already decoded answers inside addListener, in this frame: nothing to rebuild for.
    var now = true;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      final img = info.image;
      final aspect = img.height > 0 ? img.width / img.height : 0.0;
      void keep() {
        _dropPicture();
        _picture = img;
        _aspect = aspect;
      }

      if (now || !mounted) {
        keep();
      } else {
        setState(keep);
      }
    }, onError: (_, _) {});
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
    now = false;
  }

  void _unlisten() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  void _dropBanded() {
    _banded?.dispose();
    _banded = null;
  }

  void _dropPicture() {
    _dropBanded();
    _picture?.dispose();
    _picture = null;
  }

  @override
  void dispose() {
    _unlisten();
    _dropPicture();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = widget.height;
    final band = posterBand(_aspect, w, h);
    final picture = _picture;
    if (band > 0 && picture != null) {
      // drawn at the decoded width and the frame's shape, so a frame changing size reuses it
      final pw = _decoded ?? (w * _ratio).round();
      // the frame's shape to the nearest 2%, which the eye does not see stretched
      final ph = (pw * (h / w * 50).round() / 50).round();
      final banded = _banded;
      if (banded != null && (banded.width != pw || banded.height != ph)) {
        _dropBanded();
      }
      _banded ??= BandedPosters.obtain(
        widget.file.path,
        picture,
        pw,
        ph,
        pw / w,
      );
      final drawn = _banded;
      if (drawn != null) {
        return RawImage(
          image: drawn,
          width: w,
          height: h,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        );
      }
    }
    return Image(
      image: _provider!,
      width: w,
      height: h,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.fallback,
    );
  }
}

/// Banded posters already drawn, each once for its picture and size, held within a byte budget, the longest unused
/// out first. The same way a material's surface is composed once (ADR-0028).
class BandedPosters {
  BandedPosters._();

  /// What the posters may take between them. A shelf tile at 3x is 150 KB; a cover in a wall of two, a megabyte.
  static int budgetBytes = 24 * 1024 * 1024;

  static final _images = <String, ui.Image>{};
  static int _bytes = 0;

  static int _cost(ui.Image i) => i.width * i.height * 4;

  /// A handle on the banded poster of [picture] (the decoded [path]) at [width] by [height] device pixels on a screen
  /// of [pixelRatio], drawing it on a miss. The caller disposes the handle. Null when it cannot be drawn here, and the
  /// picture is shown cropped.
  static ui.Image? obtain(
    String path,
    ui.Image picture,
    int width,
    int height,
    double pixelRatio,
  ) {
    if (width <= 0 || height <= 0 || picture.height <= 0) return null;
    final key = '$path|${width}x$height@$pixelRatio';
    final have = _images.remove(key);
    if (have != null) {
      _images[key] = have;
      return have.clone();
    }
    final ui.Image image;
    try {
      image = draw(picture, width, height, pixelRatio);
    } catch (_) {
      return null;
    }
    _images[key] = image;
    _bytes += _cost(image);
    while (_bytes > budgetBytes && _images.length > 1) {
      final oldest = _images.keys.first;
      final gone = _images.remove(oldest)!;
      _bytes -= _cost(gone);
      gone.dispose();
    }
    return image.clone();
  }

  /// Forgets everything, for tests.
  static void clear() {
    for (final i in _images.values) {
      i.dispose();
    }
    _images.clear();
    _bytes = 0;
  }

  /// The poster drawn: the picture fitted to the width in the middle; above and below it its own top and bottom
  /// edges mirrored outward and blurred; behind those, in case a band is taller than the picture, the picture
  /// cropped to fill and blurred harder. The blurs are the old live ones' (6 and 12 logical pixels), at the
  /// frame's own pixel ratio, and their edges are mirrored as theirs were, so the poster looks as it did.
  static ui.Image draw(
    ui.Image picture,
    int width,
    int height,
    double pixelRatio,
  ) {
    final w = width.toDouble(), h = height.toDouble();
    final pw = picture.width.toDouble(), ph = picture.height.toDouble();
    final band = posterBand(pw / ph, w, h);
    final imageH = h - band * 2;
    final whole = Rect.fromLTWH(0, 0, pw, ph);
    Paint blur(double sigma) => Paint()
      ..filterQuality = FilterQuality.medium
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: sigma * pixelRatio,
        sigmaY: sigma * pixelRatio,
        tileMode: TileMode.mirror,
      );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..clipRect(Rect.fromLTWH(0, 0, w, h));
    // behind the bands: cropped to fill the frame
    final cropW = ph * w / h;
    canvas.drawImageRect(
      picture,
      Rect.fromLTWH((pw - cropW) / 2, 0, cropW, ph),
      Rect.fromLTWH(0, 0, w, h),
      blur(12),
    );
    // the bands: the picture flipped upside down, above and below itself
    for (final top in [band - imageH, band + imageH]) {
      canvas
        ..save()
        ..translate(0, top + imageH)
        ..scale(1, -1);
      canvas.drawImageRect(
        picture,
        whole,
        Rect.fromLTWH(0, 0, w, imageH),
        blur(6),
      );
      canvas.restore();
    }
    canvas.drawImageRect(
      picture,
      whole,
      Rect.fromLTWH(0, band, w, imageH),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final recorded = recorder.endRecording();
    try {
      return recorded.toImageSync(width, height);
    } finally {
      recorded.dispose();
    }
  }
}
