import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../tags/tag_service.dart';

/// A tag's dot, drawn in the tag's own style as the web draws its chips: a sticker with its hard shadow, a banner with
/// a notched end, a flyout with a pointed foot, a strip of tape with torn sides, a reel with its two holes. A style
/// this app does not know, or none, is a plain round dot.
class TagMark extends StatelessWidget {
  const TagMark({super.key, required this.colour, required this.style});

  final Color colour;
  final String style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final known = tagStyles.contains(style);
    // grows with the reader's text, as the icons beside the other rows do
    final grow = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Semantics(
      // the style's name, for a reader who cannot see the shape
      label: known ? tx('vocab.tag-style.$style.label') : null,
      child: CustomPaint(
        size: Size(24, 18) * grow,
        painter: _Mark(
          colour: colour,
          style: known ? style : '',
          line: scheme.onSurface.withValues(alpha: 0.55),
          hole: scheme.surface,
        ),
      ),
    );
  }
}

class _Mark extends CustomPainter {
  _Mark({
    required this.colour,
    required this.style,
    required this.line,
    required this.hole,
  });

  final Color colour, line, hole;
  final String style;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = colour;
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    Path shape(List<Offset> points) => Path()..addPolygon(points, true);
    void draw(Path p) {
      canvas.drawPath(p, fill);
      canvas.drawPath(p, edge);
    }

    switch (style) {
      case 'sticker':
        final face = Rect.fromLTWH(1, 1, w - 4, h - 4);
        final round = Radius.circular(h * 0.25);
        canvas.drawRRect(
          RRect.fromRectAndRadius(face.shift(const Offset(2.5, 2.5)), round),
          Paint()..color = line,
        );
        draw(Path()..addRRect(RRect.fromRectAndRadius(face, round)));
      case 'banner':
        draw(
          shape([
            const Offset(0, 2),
            Offset(w, 2),
            Offset(w * 0.68, h / 2),
            Offset(w, h - 2),
            Offset(0, h - 2),
          ]),
        );
      case 'flyout':
        draw(
          shape([
            const Offset(3, 0),
            Offset(w - 3, 0),
            Offset(w - 3, h * 0.6),
            Offset(w / 2, h),
            Offset(3, h * 0.6),
          ]),
        );
      case 'tape':
        final strip = Rect.fromLTWH(2, 3, w - 4, h - 6);
        canvas.drawRect(strip, Paint()..color = colour.withValues(alpha: 0.55));
        // dashed down both sides, as torn tape
        for (final x in [strip.left, strip.right]) {
          for (var y = strip.top; y < strip.bottom; y += 4) {
            canvas.drawLine(
              Offset(x, y),
              Offset(x, (y + 2.5).clamp(strip.top, strip.bottom)),
              edge..strokeWidth = 1.5,
            );
          }
        }
      case 'reel':
        draw(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(0, 2, w, h - 4),
              Radius.circular(h),
            ),
          ),
        );
        for (final x in [w * 0.22, w * 0.78]) {
          final at = Rect.fromCenter(
            center: Offset(x, h / 2),
            width: h * 0.28,
            height: h * 0.28,
          );
          canvas.drawRect(at, Paint()..color = hole);
          canvas.drawRect(at, edge);
        }
      default:
        final r = h * 0.4;
        canvas.drawCircle(Offset(w / 2, h / 2), r, fill);
    }
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.colour != colour ||
      old.style != style ||
      old.line != line ||
      old.hole != hole;
}
