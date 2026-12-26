// What a work's page says about the fields that have no pencil: nothing with no server, and with one that has not got
// the work yet, that they are the server's once it is synced.
import 'package:flutter_test/flutter_test.dart';

import '../support/work_page_rig.dart';

void main() {
  final note = find.textContaining('without a pencil');

  for (final synced in [false, true]) {
    testWidgets(
      'with no server a ${synced ? 'once synced' : 'never synced'} work says '
      'nothing of one',
      (tester) async {
        await WorkPageRig.open(tester, paired: false, synced: synced);
        expect(find.byTooltip('Edit Title'), findsOneWidget);
        expect(note, findsNothing);
      },
    );
  }

  testWidgets('a paired phone says a work has yet to be synced, and does not '
      'ask it to pair', (tester) async {
    await WorkPageRig.open(tester, synced: false);
    expect(note, findsOneWidget);
    expect(find.textContaining('once this work is synced'), findsOneWidget);
    expect(find.textContaining('Pair this phone'), findsNothing);
  });
}
