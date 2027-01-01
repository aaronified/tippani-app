import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';

double _contrast(Color a, Color b) {
  final l = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (l[1] + 0.05) / (l[0] + 0.05);
}

void main() {
  final (light, dark) = ThemeChoice().schemes(null, null);

  for (final scheme in [light, dark]) {
    final mode = scheme.brightness.name;

    testWidgets('an empty box\'s words are grey and still readable ($mode)', (
      tester,
    ) async {
      final c = TextEditingController(text: 'typed');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(scheme),
          home: Scaffold(
            body: Column(
              children: [
                TextField(controller: c),
                const TextField(decoration: InputDecoration(labelText: 'Page')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = tester
          .widget<AnimatedDefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('Page'),
                  matching: find.byType(AnimatedDefaultTextStyle),
                )
                .first,
          )
          .style
          .color!;
      final typed = tester
          .widget<EditableText>(find.byType(EditableText).first)
          .style
          .color!;
      expect(_contrast(typed, label), greaterThan(1.95));
      expect(
        _contrast(label, scheme.surfaceContainerHighest),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('a sheet has an edge ($mode)', () {
      final shape =
          buildTheme(scheme).bottomSheetTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.style, BorderStyle.solid);
      expect(shape.side.color.a, greaterThan(0));
    });
  }
}
