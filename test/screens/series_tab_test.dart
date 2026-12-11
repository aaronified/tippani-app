import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/series_tab.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/memory_library.dart';

class _Edit implements WorkEditService {
  final sent = <(String, String, double)>[];

  @override
  bool get available => true;

  @override
  Future<void> setSeries(Work work, String name, double index) async =>
      sent.add((work.title, name, index));

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

void main() {
  late MemoryLibrary lib;
  late _Edit edit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = MemoryLibrary();
    edit = _Edit();
    for (final t in ['Discworld One', 'Discworld Two', 'Discworld Three']) {
      await lib.addWork(WorkDraft(title: t, creator: 'Terry Pratchett'));
    }
    await lib.addWork(
      const WorkDraft(title: 'Unrelated', creator: 'Terry Pratchett'),
    );
  });

  Future<void> show(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        home: WorkEditScope(
          service: edit,
          child: Scaffold(body: SeriesTab(library: lib)),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'Accept puts the books in the series on the server and on the phone',
    (t) async {
      await t.runAsync(() async {});
      await show(t);
      expect(find.text('Discworld'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('series-drop-${1}')));
      await t.pump();
      await t.tap(find.textContaining('Accept').first);
      await t.pumpAndSettle();
      expect(edit.sent.map((e) => e.$2).toSet(), {'Discworld'});
      expect(edit.sent, hasLength(2), reason: 'the book left out is not sent');
      final kept = await lib.works();
      expect(
        kept.where((w) => w.details.series.startsWith('Discworld #')),
        hasLength(2),
      );
      expect(kept.firstWhere((w) => w.title == 'Unrelated').details.series, '');
    },
  );

  testWidgets('Not a series removes it and it does not come back', (t) async {
    await show(t);
    await t.tap(find.text('Not a series'));
    await t.pumpAndSettle();
    expect(find.text('Discworld'), findsNothing);
    await show(t);
    expect(find.text('Discworld'), findsNothing);
  });
}
