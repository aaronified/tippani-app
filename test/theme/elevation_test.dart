// A RAISED SURFACE CASTS A SHADOW, AND EVERY ONE CASTS IT FROM THE SAME PLACE (ADR-0118). The owner's screenshot showed
// the Library's pills and search field flat on the page.
//
// This file knows the app's `Elevation` and `Raised`, and Flutter's `Material` and `DecoratedBox`: a shadow is a few
// per cent of black a few pixels wide, which no widget test can see in a picture, so what is measured is that the
// surface asks for the shared shadow, in light and in dark.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/elevation.dart';
import 'package:tippani/theme/material_surface.dart';

void main() {
  for (final b in Brightness.values) {
    final theme = buildTheme(
      ColorScheme.fromSeed(seedColor: const Color(0xFFB4482D), brightness: b),
    );

    testWidgets('the Library\'s Filters pill is raised in $b', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: WorkFilterDock(
              catalogue: false,
              filters: WorkFilters.none,
              onOpen: (_, _) {},
            ),
          ),
        ),
      );
      final pill = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const ValueKey('works-filters')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(pill.elevation, Elevation.level(Lift.raised, b));
      expect(pill.elevation, greaterThan(0));
      expect(pill.shadowColor, Elevation.shadow(b));
    });

    testWidgets('a card casts the shared shadow in $b', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: SurfaceCard(child: Text('Walden'))),
        ),
      );
      expect(find.text('Walden'), findsOneWidget);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(Raised),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final shadows = (box.decoration as ShapeDecoration).shadows!;
      expect(shadows, Elevation.boxShadows(Lift.raised, b));
      expect(shadows, isNotEmpty);
    });

    testWidgets(
      'a filled button is raised, and lies flat while it cannot be pressed, in $b',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  FilledButton(onPressed: () {}, child: const Text('Save')),
                  const FilledButton(onPressed: null, child: Text('Use')),
                ],
              ),
            ),
          ),
        );
        Material of(String label) => tester.widget<Material>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        );
        expect(of('Save').elevation, Elevation.level(Lift.raised, b));
        expect(of('Save').elevation, greaterThan(0));
        expect(of('Use').elevation, 0);
      },
    );

    test('chips, dialogs, menus and sheets take the shared levels in $b', () {
      expect(theme.chipTheme.elevation, Elevation.level(Lift.raised, b));
      expect(theme.chipTheme.shadowColor, Elevation.shadow(b));
      expect(theme.cardTheme.elevation, Elevation.level(Lift.raised, b));
      expect(theme.dialogTheme.elevation, Elevation.level(Lift.overlay, b));
      expect(theme.popupMenuTheme.elevation, Elevation.level(Lift.overlay, b));
      expect(
        theme.bottomSheetTheme.elevation,
        Elevation.level(Lift.overlay, b),
      );
      expect(
        theme.floatingActionButtonTheme.elevation,
        Elevation.level(Lift.floating, b),
      );
    });
  }

  test('dark casts a deeper shadow than light, so it can be seen at all', () {
    for (final lift in Lift.values) {
      expect(
        Elevation.level(lift, Brightness.dark),
        greaterThan(Elevation.level(lift, Brightness.light)),
      );
      final light = Elevation.boxShadows(lift, Brightness.light).first.color.a;
      final dark = Elevation.boxShadows(lift, Brightness.dark).first.color.a;
      expect(dark, greaterThan(light));
    }
  });
}
