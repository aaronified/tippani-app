// One way to confirm and discard (finding A-01): a reader who is asked for a value in a dialog, or fills in a form,
// confirms with the tick and leaves with the cross, as on an inline edit; the tick is lit only once there is
// something to keep. This knows the buttons by the names a screen reader says.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/work_details_form_screen.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/tools/work_edit_service.dart';
import 'package:tippani/widgets/text_prompt.dart';

import '../support/memory_library.dart';
import '../support/tick.dart';

/// A server that holds one work's details and remembers what was saved to it.
class _Edit implements WorkEditService {
  final saved = <WorkDetailsEdit>[];

  @override
  Future<Map<String, Object?>> record(Work work) async => {
    'description': 'A book about a pond.',
    'genres': ['Essay'],
  };

  @override
  Future<void> saveDetails(Work work, WorkDetailsEdit edit) async =>
      saved.add(edit);

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// A page with one button that opens [form], so that leaving the form is seen.
Future<void> _open(WidgetTester t, Widget form) async {
  await t.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => form)),
            child: const Text('Open the form'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Open the form'));
  await t.pumpAndSettle();
}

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

  testWidgets('the cross leaves the work form and keeps nothing', (t) async {
    final library = MemoryLibrary();
    await _open(t, WorkFormScreen(store: library));
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Walden');
    await t.pump();
    await t.tap(find.byTooltip('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Open the form'), findsOneWidget);
    expect(await library.works(), isEmpty);
  });

  testWidgets('the cross leaves the quote form and keeps nothing', (t) async {
    final library = MemoryLibrary();
    await _open(t, QuoteFormScreen(store: library));
    await t.enterText(find.widgetWithText(TextField, 'The words'), 'Simplify.');
    await t.pump();
    expect(tickLit(t, find.byTooltip('Save')), isTrue);
    await t.tap(find.byTooltip('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Open the form'), findsOneWidget);
    expect(await library.quotes(), isEmpty);
  });

  testWidgets('a work\'s details: the tick lights only once something differs '
      'from what was read, and the cross keeps nothing', (t) async {
    final library = MemoryLibrary();
    final work = await library.addWork(const WorkDraft(title: 'Walden'));
    final edit = _Edit();
    await _open(t, WorkDetailsFormScreen(work: work, service: edit));
    final tick = find.byTooltip('Save');
    final description = find.widgetWithText(TextField, 'Description');
    expect(tickLit(t, tick), isFalse, reason: 'nothing has changed yet');
    await t.tap(tick);
    await t.pumpAndSettle();
    expect(edit.saved, isEmpty, reason: 'a plain tick sends nothing');
    await t.enterText(description, 'A book about a lake.');
    await t.pump();
    expect(tickLit(t, tick), isTrue);
    await t.enterText(description, 'A book about a pond.');
    await t.pump();
    expect(tickLit(t, tick), isFalse, reason: 'the same value again');
    await t.enterText(description, 'A book about a lake.');
    await t.pump();
    await t.tap(find.byTooltip('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Open the form'), findsOneWidget);
    expect(edit.saved, isEmpty);

    await t.tap(find.text('Open the form'));
    await t.pumpAndSettle();
    await t.enterText(description, 'A book about a lake.');
    await t.pump();
    await t.tap(tick);
    await t.pumpAndSettle();
    expect(edit.saved.single.description, 'A book about a lake.');
  });

  testWidgets('a book\'s details: a change in any one field lights the tick', (
    t,
  ) async {
    t.view.physicalSize = const Size(412, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final library = MemoryLibrary();
    final work = await library.addWork(const WorkDraft(title: 'Walden'));
    await _open(t, WorkDetailsFormScreen(work: work, service: _Edit()));
    final tick = find.byTooltip('Save');
    final fields = find.byType(TextField);
    // description, genres, subtitle, series and its number, publisher, pages, ISBN, links
    expect(fields, findsNWidgets(9));
    for (var i = 0; i < 9; i++) {
      final was = t.widget<TextField>(fields.at(i)).controller!.text;
      await t.enterText(fields.at(i), '${was}7');
      await t.pump();
      expect(tickLit(t, tick), isTrue, reason: 'field $i changed');
      await t.enterText(fields.at(i), was);
      await t.pump();
      expect(tickLit(t, tick), isFalse, reason: 'field $i put back');
    }
  });
}
