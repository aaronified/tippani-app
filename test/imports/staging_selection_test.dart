// Pending import with a quote ticked (findings A-20, A-21, A-22). A reader ticks a quote and reads the bar that
// appears: what it says in words comes first and the run of colours after. Locations offers its six operations with a
// capital each, and Move to lists the library's works under a fade where they do not all fit. Setup is one waiting
// import and a library of works, as the server would answer.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/screens/staging_screen.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

import '../support/fake_checks.dart';

class _Imports extends FakeImports {
  @override
  Future<List<WorkChoice>> destinations() async => [
    for (var i = 1; i <= 30; i++)
      WorkChoice('book', i, 'A book numbered $i', 1900 + i, 'Somebody'),
  ];
}

FakeImports _imports() => _Imports()
  ..staging = const Staging(
    pending: 1,
    total: 1,
    batches: [],
    works: [
      StagedWork(
        id: 4,
        batchId: 1,
        kind: 'book',
        title: 'Walden',
        author: '',
        year: 0,
        quotes: 1,
        targetId: 0,
        targetTitle: '',
        targetYear: 0,
        ambiguous: false,
        pinned: false,
      ),
    ],
    quotes: [
      StagedQuote(
        id: 11,
        workId: 4,
        text: 'Simplify, simplify.',
        note: '',
        translation: '',
        color: 'yellow',
        favorite: false,
        chapter: '',
        location: '',
        character: '',
        actor: '',
        timestamp: '',
        tags: [],
      ),
    ],
  );

Future<void> _tickOne(WidgetTester t) async {
  t.view.physicalSize = const Size(412, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: StagingScreen(service: _imports())));
  await t.pumpAndSettle();
  await t.tap(find.byType(Checkbox).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the worded actions come first in the bar, on the screen, and '
      'the colours follow them', (t) async {
    await _tickOne(t);
    final fields = t.getRect(find.text('Edit fields'));
    final locations = t.getRect(find.text('Locations'));
    final yellow = t.getRect(find.byTooltip('Make it yellow'));
    expect(fields.left, greaterThanOrEqualTo(0));
    expect(locations.right, lessThanOrEqualTo(412));
    expect(find.text('Edit fields').hitTestable(), findsOneWidget);
    expect(find.text('Locations').hitTestable(), findsOneWidget);
    expect(yellow.left, greaterThan(locations.right));
  });

  testWidgets('the six operations of Locations start with a capital', (
    t,
  ) async {
    await _tickOne(t);
    await t.tap(find.text('Locations'));
    await t.pumpAndSettle();
    for (final op in [
      'Add',
      'Subtract',
      'Multiply',
      'Divide',
      'Set to',
      'Reset',
    ]) {
      expect(find.widgetWithText(ChoiceChip, op), findsOneWidget);
    }
    expect(find.text('subtract'), findsNothing);
  });

  testWidgets('Move to: a list of works longer than its room fades at its '
      'foot, and no longer once it is scrolled to the end', (t) async {
    await _tickOne(t);
    final move = find.text('Move to…');
    await t.ensureVisible(move);
    await t.pumpAndSettle();
    await t.tap(move);
    await t.pumpAndSettle();
    final first = find.text('A book numbered 1');
    expect(first, findsOneWidget);
    final list = find
        .ancestor(of: first, matching: find.byType(ListView))
        .first;
    final fade = find.ancestor(of: list, matching: find.byType(EdgeMask)).first;
    expect(t.widget<EdgeMask>(fade).after, isTrue);
    await t.drag(list, const Offset(0, -5000));
    await t.pumpAndSettle();
    expect(find.text('A book numbered 30'), findsOneWidget);
    expect(
      t
          .widget<EdgeMask>(
            find
                .ancestor(
                  of: find.text('A book numbered 30'),
                  matching: find.byType(EdgeMask),
                )
                .first,
          )
          .after,
      isFalse,
    );
  });
}
