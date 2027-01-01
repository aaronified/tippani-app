import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

/// WHERE GRIMMORY CANNOT HOLD A VALUE, THE FIELD WEARS A DOT AND THE DOT SAYS WHY. The server's record of the work names the
/// fields; the reader sees a dot beside Year and presses it.
void main() {
  Future<void> reveal(WidgetTester t, Finder f) => t.scrollUntilVisible(
    f,
    200,
    scrollable: WorkPageRig.pageScroll,
    maxScrolls: 30,
  );

  testWidgets('a year Grimmory cannot hold shows a dot that says so', (
    t,
  ) async {
    await WorkPageRig.open(
      t,
      record: {
        'published_year': -300,
        'grimmory_limited': [
          {'field': 'published_year', 'why': 'range'},
        ],
      },
    );
    final dot = find.byTooltip('Year in Grimmory');
    await reveal(t, dot);
    expect(dot, findsOneWidget);
    expect(find.byTooltip('Publisher in Grimmory'), findsNothing);
    await t.tap(dot);
    await t.pumpAndSettle();
    expect(
      find.textContaining('Grimmory cannot hold this value'),
      findsOneWidget,
    );
    expect(find.textContaining('a sync will not replace it'), findsOneWidget);
  });

  testWidgets('a work Grimmory holds as it is shows no dot', (t) async {
    await WorkPageRig.open(t, record: {'grimmory_limited': []});
    await WorkPageRig.showEmptyFields(t);
    await reveal(t, find.byTooltip('Edit Year'));
    expect(find.byTooltip(RegExp(r' in Grimmory$')), findsNothing);
  });

  testWidgets('a reason the app does not know says the generic sentence', (
    t,
  ) async {
    await WorkPageRig.open(
      t,
      record: {
        'grimmory_limited': [
          {'field': 'publisher', 'why': 'something-new'},
        ],
      },
    );
    final dot = find.byTooltip('Publisher in Grimmory');
    await reveal(t, dot);
    await t.tap(dot);
    await t.pumpAndSettle();
    expect(
      find.textContaining('Grimmory stored something other'),
      findsOneWidget,
    );
  });

  testWidgets('each reason has its own sentence, on the description too', (
    t,
  ) async {
    await WorkPageRig.open(
      t,
      record: {
        'grimmory_limited': [
          {'field': 'description', 'why': 'length'},
        ],
      },
    );
    final dot = find.byTooltip('Description in Grimmory');
    await reveal(t, dot);
    await t.tap(dot);
    await t.pumpAndSettle();
    expect(find.textContaining('room for less than this'), findsOneWidget);
  });
}
