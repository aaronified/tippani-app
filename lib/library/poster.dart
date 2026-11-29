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

/// A cover picture in a frame. A picture taller than the frame fills it, cropped. A wider one, such as the square
/// covers Audiobookshelf keeps, stays whole in the middle, and the band above and the band below are its own top and
/// bottom edges mirrored outward and blurred, so the poster is the frame's shape without cutting the picture.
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
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double _aspect = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(Poster old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path) {
      _aspect = 0;
      _resolve();
    }
  }

  void _resolve() {
    _unlisten();
    final stream = FileImage(widget.file)
        .resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener((info, _) {
      final w = info.image.width, h = info.image.height;
      if (mounted && h > 0 && w / h != _aspect) setState(() => _aspect = w / h);
    }, onError: (_, _) {});
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _unlisten() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = widget.height;
    final band = posterBand(_aspect, w, h);
    Widget picture(BoxFit fit) => Image.file(
      widget.file,
      width: w,
      height: h,
      fit: fit,
      errorBuilder: (_, _, _) => widget.fallback,
    );
    if (band <= 0) return picture(BoxFit.cover);
    final imageH = h - band * 2;
    Widget mirrored({required bool top}) => Positioned(
      left: 0,
      width: w,
      height: imageH,
      top: top ? band - imageH : band + imageH,
      child: ImageFiltered(
        key: ValueKey(top ? 'poster-mirror-top' : 'poster-mirror-bottom'),
        imageFilter: ui.ImageFilter.blur(
          sigmaX: 6,
          sigmaY: 6,
          tileMode: TileMode.mirror,
        ),
        child: Transform.flip(
          flipY: true,
          child: Image.file(
            widget.file,
            width: w,
            height: imageH,
            fit: BoxFit.fill,
          ),
        ),
      ),
    );
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // behind the bands, in case a band is taller than the picture is
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 12,
                sigmaY: 12,
                tileMode: TileMode.mirror,
              ),
              child: picture(BoxFit.cover),
            ),
          ),
          mirrored(top: true),
          mirrored(top: false),
          Positioned(
            left: 0,
            top: band,
            width: w,
            height: imageH,
            child: Image.file(
              widget.file,
              width: w,
              height: imageH,
              fit: BoxFit.fill,
              errorBuilder: (_, _, _) => widget.fallback,
            ),
          ),
        ],
      ),
    );
  }
}
