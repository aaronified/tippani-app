import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../detail/image_viewer.dart' show paintChecks;
import '../detail/inline_edit.dart' show EditKeys;
import 'framing.dart';
import '../widgets/dialogs.dart';

/// Opens the frame editor for a picture of a person or a character and answers the framed PNG, or null when the
/// reader backs out. A reframe left unmoved also answers null: keeping it would re-encode a picture for no change.
Future<Uint8List?> showFrame(
  BuildContext context, {
  required Uint8List bytes,
  required String name,
  bool reframing = false,
}) => showDialog<Uint8List>(
  context: context,
  barrierDismissible: false,
  builder: (_) => FrameDialog(bytes: bytes, name: name, reframing: reframing),
);

/// Whether there is a kept picture here to reframe: [file] is on the phone and can be drawn. A record can name a
/// picture the server has since lost, or a vector drawing, and a frame cannot be moved over either.
Future<bool> canReframe(File? file) async {
  if (file == null) return false;
  try {
    final img = await decodePicture(await file.readAsBytes());
    img?.dispose();
    return img != null;
  } on FileSystemException {
    return false;
  }
}

/// What a chosen picture becomes: left as it is when it already fits the circle, framed in the editor when it would
/// be cut, and null when the reader backed out of the editor. A picture the phone cannot draw (a vector drawing) goes
/// as it is.
Future<Uint8List?> frameIfNeeded(
  BuildContext context,
  Uint8List bytes,
  String name,
) async {
  final img = await decodePicture(bytes);
  if (img == null || !needsFrame(img.width, img.height)) return bytes;
  if (!context.mounted) return null;
  return showFrame(context, bytes: bytes, name: name);
}

/// The frame editor: drag to move, pinch or the slider to zoom, and two presses for the two extremes (fill the frame,
/// or show all of it with the frame filled out from the picture's own edge colour).
class FrameDialog extends StatefulWidget {
  const FrameDialog({
    super.key,
    required this.bytes,
    required this.name,
    this.reframing = false,
  });

  final Uint8List bytes;
  final String name;
  final bool reframing;

  @override
  State<FrameDialog> createState() => _FrameDialogState();
}

class _FrameDialogState extends State<FrameDialog> {
  ui.Image? _img;
  Edges _edges = Edges.none;
  Placement? _place, _start;
  bool _problem = false, _saving = false;
  Placement? _from;
  Offset _grab = Offset.zero;
  double _stage = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final img = await decodePicture(widget.bytes);
    if (!mounted) return;
    if (img == null) {
      setState(() => _problem = true);
      return;
    }
    final edges = await edgeColours(img);
    if (!mounted) return;
    setState(() {
      _img = img;
      _edges = edges;
      _start = startPlacement(img.width, img.height);
      _place = _start;
    });
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  bool get _moved => _place != null && _start != null && !_place!.near(_start!);

  /// A new picture differs from what is stored from the start; a reframe only once it has moved.
  bool get _armed =>
      !_saving && _place != null && (!widget.reframing || _moved);

  void _move(Placement p) {
    final img = _img;
    if (img == null) return;
    setState(() => _place = clampPlacement(p, img.width, img.height));
  }

  Future<void> _keep() async {
    final img = _img, p = _place;
    if (img == null || p == null || _saving) return;
    if (widget.reframing && !_moved) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final png = await renderFramePng(img, p, _edges);
    if (!mounted) return;
    if (png == null) {
      setState(() {
        _saving = false;
        _problem = true;
      });
      return;
    }
    Navigator.of(context).pop(png);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final img = _img, p = _place;
    final range = img == null ? null : sizes(img.width, img.height);
    return Dialog(
      constraints: ownWidthDialog,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('frame.dialog.title', {'name': widget.name}),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // the app's one tick-and-cross pair: the tick lights when the framing differs from what is kept
                  EditKeys(
                    label: context.tr('app.frame.what'),
                    armed: _armed && !_saving,
                    onSave: _armed && !_saving
                        ? _keep
                        : () => Navigator.of(context).pop(),
                    onDiscard: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, box) {
                  _stage = box.maxWidth;
                  return Semantics(
                    label: context.tr('frame.stage.aria', {
                      'name': widget.name,
                    }),
                    child: GestureDetector(
                      key: const ValueKey('frame-stage'),
                      onScaleStart: (d) {
                        _from = _place;
                        _grab = d.focalPoint;
                      },
                      onScaleUpdate: (d) {
                        final from = _from;
                        if (from == null) return;
                        final moved = (d.focalPoint - _grab) / _stage;
                        _move(
                          Placement(
                            from.size * d.scale,
                            from.x + moved.dx,
                            from.y + moved.dy,
                          ),
                        );
                      },
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ClipRect(
                          child: img == null || p == null
                              ? Center(
                                  child: _problem
                                      ? Text(
                                          context.tr('frame.problem.load'),
                                          textAlign: TextAlign.center,
                                        )
                                      : Text(
                                          context.tr('common.state.loading'),
                                        ),
                                )
                              : CustomPaint(
                                  painter: _FramePainter(
                                    img,
                                    p,
                                    _edges,
                                    theme.colorScheme.scrim,
                                    theme.colorScheme.surfaceContainer,
                                    theme.colorScheme.surfaceContainerHighest,
                                  ),
                                  size: Size.infinite,
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('frame.hint.face'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (p != null && range != null) ...[
                Row(
                  children: [
                    Text(context.tr('frame.zoom.label')),
                    Expanded(
                      child: Slider(
                        key: const ValueKey('frame-zoom'),
                        min: range.contain,
                        max: math.max(range.cover * 4, range.contain + 0.01),
                        value: p.size.clamp(
                          range.contain,
                          math.max(range.cover * 4, range.contain + 0.01),
                        ),
                        onChanged: (v) => _move(p.copyWith(size: v)),
                      ),
                    ),
                    Text('${(p.size / range.cover * 100).round()}%'),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    Tooltip(
                      message: context.tr('frame.fill.tip'),
                      child: OutlinedButton(
                        key: const ValueKey('frame-fill'),
                        onPressed: () => _move(Placement(range.cover, 0, 0)),
                        child: Text(context.tr('frame.fill.label')),
                      ),
                    ),
                    Tooltip(
                      message: context.tr('frame.fit.tip'),
                      child: OutlinedButton(
                        key: const ValueKey('frame-fit'),
                        onPressed: () => _move(Placement(range.contain, 0, 0)),
                        child: Text(context.tr('frame.fit.label')),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The framed picture, with what the circle will cut dimmed.
class _FramePainter extends CustomPainter {
  _FramePainter(
    this.img,
    this.place,
    this.edges,
    this.scrim,
    this.checkA,
    this.checkB,
  );
  final ui.Image img;
  final Placement place;
  final Edges edges;
  final Color scrim, checkA, checkB;

  @override
  void paint(Canvas canvas, Size size) {
    paintChecks(canvas, size, checkA, checkB);
    paintFrame(canvas, img, place, edges, size.width);
    final outside = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Offset.zero & size)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(outside, Paint()..color = scrim.withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.place != place || old.img != img || old.edges != edges;
}
