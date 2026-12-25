import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../capture/page_adjuster.dart';
import '../capture/page_geometry.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/large_text.dart';
import '../widgets/message_bar.dart';

/// Straightens and crops a photographed page before it is read. The app first works out how the page is tilted and
/// where the text is (both can be changed): turn the picture with the slider or the nudge buttons, and drag the
/// corners of the frame to keep only the text. Pops the path of the adjusted picture; Use as is pops the original.
class AdjustScreen extends StatefulWidget {
  const AdjustScreen({super.key, required this.imagePath, this.adjuster});

  final String imagePath;
  final PageAdjuster? adjuster;

  @override
  State<AdjustScreen> createState() => _AdjustScreenState();
}

const _whole = Rect.fromLTRB(0, 0, 1, 1);

class _AdjustScreenState extends State<AdjustScreen> {
  late final PageAdjuster _adjuster =
      widget.adjuster ?? const DevicePageAdjuster();
  double _aspect = 3 / 4;
  bool _ready = false;
  bool _busy = true;
  double _angle = 0;
  Rect _crop = _whole;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _auto();
  }

  /// Works out the tilt and the text's area again, replacing any changes by hand.
  Future<void> _auto() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final g = await _adjuster.analyse(widget.imagePath);
      if (!mounted) return;
      setState(() {
        _aspect = g.width / math.max(1, g.height);
        _angle = g.angle.clamp(-15, 15).toDouble();
        _crop = clampCrop(g.crop);
        _ready = true;
      });
    } on Object {
      if (mounted) {
        setState(
          () => _problem = context.tr(
            'app.adjust.the_picture_could_not_be_looked',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() => setState(() {
    _angle = 0;
    _crop = _whole;
  });

  void _turn(double d) =>
      setState(() => _angle = (_angle + d).clamp(-15, 15).toDouble());

  Future<void> _use() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final path = await _adjuster.render(widget.imagePath, _angle, _crop);
      if (mounted) Navigator.of(context).pop(path);
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _problem = context.tr('app.adjust.the_picture_could_not_be_adjusted');
        });
      }
    }
  }

  /// A corner's touch box; the stage keeps half of it free round the picture, so a corner is never cut by the edge.
  static const double _handleBox = 44;

  /// The round mark drawn at a corner.
  static const double _dot = 18;

  /// The least room between the picture and either side of the screen.
  static const double _side = 32;

  Widget _handle(
    Key key,
    Offset at,
    void Function(Offset delta, Size stage) move,
    Size stage,
  ) => Positioned(
    left: at.dx - _handleBox / 2,
    top: at.dy - _handleBox / 2,
    // A drag recogniser that wins the moment a finger lands: inside a scrolling page an ordinary pan loses to the
    // page's own scroll on any drag that goes mostly up or down, and the corner would never move.
    child: RawGestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      gestures: {
        ImmediateMultiDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              ImmediateMultiDragGestureRecognizer
            >(
              () => ImmediateMultiDragGestureRecognizer(),
              (r) => r.onStart = (_) => _Drag((d) => move(d, stage)),
            ),
      },
      child: SizedBox(
        width: _handleBox,
        height: _handleBox,
        child: Center(
          child: Container(
            width: _dot,
            height: _dot,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 3,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// The two answers: the adjusted picture, or the one that was taken.
  Widget _answers(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    alignment: WrapAlignment.center,
    children: [
      FilledButton(
        onPressed: _busy || !_ready ? null : _use,
        child: Text(context.tr('app.adjust.use_this')),
      ),
      OutlinedButton(
        onPressed: _busy && _problem == null
            ? null
            : () => Navigator.of(context).pop(widget.imagePath),
        child: Text(context.tr('app.adjust.use_as_is')),
      ),
    ],
  );

  /// How tall the controls under the picture may be on a [page] this high. Where the phone is too short for this text
  /// size the answers stand below them, and the controls take only what the picture can spare: never less than the
  /// turn slider's line.
  double _controlsRoom(BuildContext context, double page) =>
      isShortAtLargeText(context)
      ? math.max(64, math.min(page * 0.4, page - 300))
      : MediaQuery.sizeOf(context).height * 0.5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final short = isShortAtLargeText(context);
    // the scrolling as it is above the page, without the hold on the end that AboveTheMessage puts on its lists
    final scrolls = ScrollConfiguration.of(context);
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('app.adjust.straighten_and_crop')),
      ),
      body: AboveTheMessage(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, page) => Column(
              children: [
                Expanded(
                  child: !_ready
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: _sideRoom(context) - _handleBox / 2,
                          ),
                          child: LayoutBuilder(
                            builder: (context, room) {
                              // The picture is fitted into the room above the controls, inset by half a handle on every side,
                              // so the whole picture and all four corners are on the screen whatever its shape.
                              const inset = _handleBox / 2;
                              final w = math.max(
                                1.0,
                                room.maxWidth - inset * 2,
                              );
                              final h = math.max(
                                1.0,
                                room.maxHeight - inset * 2,
                              );
                              final stage = w / h > _aspect
                                  ? Size(h * _aspect, h)
                                  : Size(w, w / _aspect);
                              return Center(
                                child: SizedBox(
                                  key: const Key('adjust-stage'),
                                  width: stage.width + inset * 2,
                                  height: stage.height + inset * 2,
                                  child: _stage(context, stage),
                                ),
                              );
                            },
                          ),
                        ),
                ),
                // the controls keep their place under the picture; on a short screen at a large text size they scroll,
                // and the two answers stay at the foot (ADR-0150)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: _controlsRoom(context, page.maxHeight),
                  ),
                  // in the little room left here the turn slider stays first when a message comes: these controls are
                  // not a list to keep at its end
                  child: ScrollConfiguration(
                    behavior: scrolls,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_busy) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(),
                          ],
                          if (_problem != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _problem!,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ],
                          if (_ready) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: context.tr(
                                    'app.adjust.turn_anticlockwise',
                                  ),
                                  icon: const Icon(Ti.rotate),
                                  onPressed: _busy ? null : () => _turn(-0.5),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackShape: const _FromCentreTrack(),
                                      // a mark at each step would be lit from the left end, against the track
                                      tickMarkShape:
                                          SliderTickMarkShape.noTickMark,
                                    ),
                                    child: Slider(
                                      value: _angle,
                                      min: -15,
                                      max: 15,
                                      divisions: 60,
                                      label: '${_angle.toStringAsFixed(1)}°',
                                      onChanged: _busy
                                          ? null
                                          : (v) => setState(() => _angle = v),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: context.tr(
                                    'app.adjust.turn_clockwise',
                                  ),
                                  icon: const Icon(Ti.rotateClockwise),
                                  onPressed: _busy ? null : () => _turn(0.5),
                                ),
                              ],
                            ),
                            Center(
                              child: Text(
                                context.tr('app.adjust.turned_angle', {
                                  'angle': _angle.toStringAsFixed(1),
                                }),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _auto,
                                  icon: const Icon(Ti.wand),
                                  label: Text(
                                    context.tr('board.columns.auto.label'),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _reset,
                                  icon: const Icon(Ti.reload),
                                  label: Text(
                                    context.tr('staging.formula.example.reset'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (!short) ...[
                            const SizedBox(height: 16),
                            _answers(context),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (short)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: _answers(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// How far in from the screen's sides the picture starts. Android takes a swipe from either edge as Back, so a corner's
  /// mark stays clear of that strip, however wide the phone says it is.
  double _sideRoom(BuildContext context) {
    final back = MediaQuery.systemGestureInsetsOf(context);
    return math.max(_side, math.max(back.left, back.right) + _dot / 2 + 1);
  }

  /// The picture, the frame and its four corners, on a stage of [stage] set [_handleBox] / 2 in from every edge of the
  /// box it is drawn in, so a corner at the picture's edge is whole and can be pressed.
  Widget _stage(BuildContext context, Size stage) {
    final theme = Theme.of(context);
    const inset = _handleBox / 2;
    Offset px(double fx, double fy) =>
        Offset(inset + fx * stage.width, inset + fy * stage.height);
    void drag(
      Offset d,
      Size s, {
      bool l = false,
      bool t = false,
      bool r = false,
      bool b = false,
    }) {
      final dx = d.dx / s.width, dy = d.dy / s.height;
      setState(
        () => _crop = clampCrop(
          Rect.fromLTRB(
            _crop.left + (l ? dx : 0),
            _crop.top + (t ? dy : 0),
            _crop.right + (r ? dx : 0),
            _crop.bottom + (b ? dy : 0),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned(
          left: inset,
          top: inset,
          width: stage.width,
          height: stage.height,
          child: ClipRect(
            child: ColoredBox(
              color: Colors.white,
              child: Transform.rotate(
                angle: _angle * math.pi / 180,
                child: Image.file(
                  File(widget.imagePath),
                  fit: BoxFit.fill,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: inset,
          top: inset,
          width: stage.width,
          height: stage.height,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _FramePainter(_crop, theme.colorScheme.primary),
            ),
          ),
        ),
        _handle(
          const Key('crop-tl'),
          px(_crop.left, _crop.top),
          (d, s) => drag(d, s, l: true, t: true),
          stage,
        ),
        _handle(
          const Key('crop-tr'),
          px(_crop.right, _crop.top),
          (d, s) => drag(d, s, r: true, t: true),
          stage,
        ),
        _handle(
          const Key('crop-bl'),
          px(_crop.left, _crop.bottom),
          (d, s) => drag(d, s, l: true, b: true),
          stage,
        ),
        _handle(
          const Key('crop-br'),
          px(_crop.right, _crop.bottom),
          (d, s) => drag(d, s, r: true, b: true),
          stage,
        ),
      ],
    );
  }
}

/// The turn slider's track: filled from the middle, which is no turn, to the thumb. Material's fills from the left end,
/// where 0° would read as half of something.
class _FromCentreTrack extends RoundedRectSliderTrackShape {
  const _FromCentreTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    required TextDirection textDirection,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    Paint paintOf(Color? off, Color? on) =>
        Paint()
          ..color = ColorTween(begin: off, end: on).evaluate(enableAnimation)!;
    final round = Radius.circular(track.height / 2);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(track, round),
      paintOf(
        sliderTheme.disabledInactiveTrackColor,
        sliderTheme.inactiveTrackColor,
      ),
    );
    final middle = track.center.dx;
    if (thumbCenter.dx == middle) return;
    context.canvas.drawRect(
      Rect.fromLTRB(
        math.min(middle, thumbCenter.dx),
        track.top - additionalActiveTrackHeight / 2,
        math.max(middle, thumbCenter.dx),
        track.bottom + additionalActiveTrackHeight / 2,
      ),
      paintOf(
        sliderTheme.disabledActiveTrackColor,
        sliderTheme.activeTrackColor,
      ),
    );
  }
}

/// Darkens what the crop leaves out and outlines what it keeps.
class _FramePainter extends CustomPainter {
  _FramePainter(this.crop, this.colour);
  final Rect crop;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(
      crop.left * size.width,
      crop.top * size.height,
      crop.right * size.width,
      crop.bottom * size.height,
    );
    final shade = Paint()..color = const Color(0x88000000);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRect(r),
      ),
      shade,
    );
    canvas.drawRect(
      r,
      Paint()
        ..color = colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.crop != crop || old.colour != colour;
}

/// What a finger dragging a corner does: each movement is handed on as it is.
class _Drag implements Drag {
  _Drag(this.moved);
  final void Function(Offset delta) moved;

  @override
  void update(DragUpdateDetails details) => moved(details.delta);

  @override
  void end(DragEndDetails details) {}

  @override
  void cancel() {}
}
