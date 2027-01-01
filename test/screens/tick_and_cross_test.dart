// One way to confirm and discard (finding A-01): a reader who is asked for a value in a dialog, or fills in a form,
// confirms with the tick and leaves with the cross, as on an inline edit; the tick is lit only once there is
// something to keep. This knows the buttons by the names a screen reader says.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/widgets/text_prompt.dart';

import '../support/memory_library.dart';
import '../support/tick.dart';

void main() {
  testWidgets(
    'a dialog that asks for a value ends in the tick and the cross; '
    'the tick lights when what is typed differs, and the cross keeps nothing',
    (t) async {
      String? answer = 'unasked';
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answer = await askText(
                context,
                title: 'Name this colour',
                action: 'Save',
                initial: 'Fact',
              ),
              child: const Text('Ask'),
            ),
          ),
        ),
      );
      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      final tick = find.byTooltip('Save');
      final cross = find.byTooltip('Cancel');
      expect(find.text('Save'), findsNothing, reason: 'no worded button');
      expect(find.text('Cancel'), findsNothing);
      expect(tickLit(t, tick), isFalse, reason: 'nothing has changed yet');
      await t.enterText(find.byType(TextField), 'Doubt');
      await t.pump();
      expect(tickLit(t, tick), isTrue);
      await t.enterText(find.byType(TextField), 'Fact');
      await t.pump();
      expect(tickLit(t, tick), isFalse, reason: 'the same value again');

      await t.tap(cross);
      await t.pumpAndSettle();
      expect(answer, isNull);

      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Doubt');
      await t.pump();
      await t.tap(tick);
      await t.pumpAndSettle();
      expect(answer, 'Doubt');
    },
  );

  testWidgets('the work form is saved with the tick in its bar, lit once it '
      'has a title', (t) async {
    final library = MemoryLibrary();
    await t.pumpWidget(MaterialApp(home: WorkFormScreen(store: library)));
    await t.pumpAndSettle();
    final tick = find.byTooltip('Save');
    expect(find.text('Save'), findsNothing);
    expect(find.byTooltip('Cancel'), findsOneWidget);
    expect(tickLit(t, tick), isFalse);
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Walden');
    await t.pump();
    expect(tickLit(t, tick), isTrue);
    await t.tap(tick);
    await t.pumpAndSettle();
    expect((await library.works()).single.title, 'Walden');
  });
}
