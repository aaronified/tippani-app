import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';

import '../support/work_page_rig.dart';

/// Changing a detail of a work: the words turn into a field where they stand, and one change asks to be confirmed once.
void main() {
  final theme = buildTheme(ColorScheme.fromSeed(seedColor: tippaniSeed));

  Finder inRow(String key, Finder what) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: what);

  testWidgets('a title edited in place gets no box and stays at the end of its '
      'row', (tester) async {
    await WorkPageRig.open(tester, theme: theme);
    final before = tester.getRect(inRow('work-title', find.text('Walden')));
    await tester.tap(find.byTooltip('Edit Title'));
    await tester.pumpAndSettle();
    final decoration = tester
        .widget<InputDecorator>(
          inRow('work-title', find.byType(InputDecorator)),
        )
        .decoration;
    expect(decoration.enabledBorder, InputBorder.none);
    expect(decoration.focusedBorder, InputBorder.none);
    final field = tester.renderObject<RenderEditable>(
      inRow(
        'work-title',
        find.byElementPredicate(
          (e) => e.renderObject is RenderEditable,
          description: 'the editable text',
        ),
      ).last,
    );
    final typed = field.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 6),
    );
    final right = field.localToGlobal(Offset(typed.last.right, 0)).dx;
    // the tick and cross take one key's room more than the pencil did, and nothing else moves the words
    expect((before.right - right).abs(), lessThanOrEqualTo(48));
  });

  testWidgets('the author is changed in its row, with no dialog over it', (
    tester,
  ) async {
    final rig = await WorkPageRig.open(tester, creator: 'Henry Thoreau');
    await tester.tap(find.byTooltip('Edit Author'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    final field = inRow('work-creator', find.byType(TextField));
    expect(tester.widget<TextField>(field).controller!.text, 'Henry Thoreau');
    await tester.enterText(field, 'H. D. Thoreau');
    await tester.pump();
    await tester.tap(find.byTooltip('Save Author'));
    await tester.pumpAndSettle();
    expect((await rig.library.work(rig.workId))!.creator, 'H. D. Thoreau');
    expect(inRow('work-creator', find.text('H. D. Thoreau')), findsOneWidget);
  });

  testWidgets('the Year is changed in its row, with one tick and one cross and '
      'no dialog', (tester) async {
    final rig = await WorkPageRig.open(tester);
    await WorkPageRig.showEmptyFields(tester);
    await tester.tap(find.byTooltip('Edit Date'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.byTooltip('Discard Date'), findsOneWidget);
    final save = find.byTooltip('Save Date');
    expect(save, findsOneWidget);
    Color? fill() => tester
        .widget<IconButton>(
          find.ancestor(of: save, matching: find.byType(IconButton)),
        )
        .style
        ?.backgroundColor
        ?.resolve({});
    expect(fill(), isNull, reason: 'nothing has changed yet');
    await tester.enterText(inRow('work-year', find.byType(TextField)), '1854');
    await tester.pump();
    expect(fill(), isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Save Date'), findsNothing);
    expect(find.byTooltip('Edit Date'), findsOneWidget);
    expect((await rig.library.work(rig.workId))!.year, 1854);
  });
}
