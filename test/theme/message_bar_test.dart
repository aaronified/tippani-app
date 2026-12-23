import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';

// The message bar at the foot of a page casts a soft shadow all round. Flutter cuts that shadow at the edge of the
// margin around the bar, so a margin narrower than the shadow shows as a straight grey edge under the message. This
// looks at the pixels: under the bar the page must come back to its own colour gradually, with no step.

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'the message bar\'s shadow fades out with no edge (${brightness.name})',
      (t) async {
        t.view.physicalSize = const Size(412, 600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        // flutter_test draws shadows as solid outlines unless told not to
        debugDisableShadows = false;
        try {
          final shot = GlobalKey();
          final messenger = GlobalKey<ScaffoldMessengerState>();
          await t.pumpWidget(
            RepaintBoundary(
              key: shot,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                scaffoldMessengerKey: messenger,
                theme: buildTheme(
                  ColorScheme.fromSeed(
                    seedColor: Colors.teal,
                    brightness: brightness,
                  ),
                ),
                // a flat mid grey: a black shadow shows on it in either theme
                // tabs under the message, as on the app's own pages: the message has page below it to shade
                home: const Scaffold(
                  backgroundColor: Color(0xFF808080),
                  bottomNavigationBar: SizedBox(height: 80),
                ),
              ),
            ),
          );
          messenger.currentState!.showSnackBar(
            const SnackBar(content: Text('Saved to your library.')),
          );
          await t.pumpAndSettle();

          final bar = t.getRect(
            find
                .descendant(
                  of: find.byType(SnackBar),
                  matching: find.byType(Material),
                )
                .first,
          );
          final boundary =
              shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final (width, bytes) = (await t.runAsync(() async {
            final image = await boundary.toImage();
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return (image.width, data!);
          }))!;
          // the column down from the middle of the bar to the foot of the screen
          final x = bar.center.dx.round();
          final below = [
            for (var y = bar.bottom.ceil() + 1; y < 600; y++)
              bytes.getUint8((y * width + x) * 4),
          ];
          expect(below.length, greaterThan(8));
          for (var i = 1; i < below.length; i++) {
            expect(
              (below[i] - below[i - 1]).abs(),
              lessThanOrEqualTo(8),
              reason: 'an edge ${i + 1} pixels under the bar: $below',
            );
          }
        } finally {
          debugDisableShadows = true;
        }
      },
    );
  }
}
