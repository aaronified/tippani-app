import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart' show MonogramCover;
import 'package:tippani/screens/series_tab.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/memory_library.dart';
import '../support/tick.dart';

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

  testWidgets('each book in a suggestion shows its cover, year and kind', (
    t,
  ) async {
    await lib.addWork(
      const WorkDraft(title: 'Mort One', creator: 'P', year: 1987),
    );
    await lib.addWork(
      const WorkDraft(title: 'Mort Two', creator: 'P', year: 1991),
    );
    await lib.addWork(
      const WorkDraft(title: 'Mort Three', creator: 'P', year: 1996),
    );
    t.view.physicalSize = const Size(412, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await show(t);
    expect(find.text('1987 · Book'), findsOneWidget);
    expect(find.text('1991 · Book'), findsOneWidget);
    expect(find.byType(MonogramCover), findsNWidgets(6));
  });

  testWidgets('at 150% text on a small phone the three answers stay on the '
      'card and can still be pressed', (t) async {
    t.view.physicalSize = const Size(360, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: WorkEditScope(
          service: edit,
          child: Scaffold(body: SeriesTab(library: lib)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (final label in ['Not a series', 'Accept']) {
      final r = t.getRect(find.textContaining(label).first);
      expect(r.right, lessThanOrEqualTo(360), reason: label);
    }
  });

  testWidgets(
    'the name is changed in a dialog that ends in the cross and the tick',
    (t) async {
      await show(t);
      await t.tap(find.text('Rename'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Cancel'), findsOneWidget);
      final save = find.byTooltip('Save');
      // an empty name cannot be saved: the tick is not lit, and pressing it leaves the dialog open
      await t.enterText(find.byType(TextField), '');
      await t.pump();
      expect(tickLit(t, save), isFalse);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await t.enterText(find.byType(TextField), 'The Earthsea Cycle');
      await t.pump();
      await t.tap(save);
      await t.pumpAndSettle();
      expect(find.text('The Earthsea Cycle'), findsOneWidget);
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
