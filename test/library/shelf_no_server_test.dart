// A work's shelf with no server, and with a server that has not got the work yet (A-304).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/work_page_rig.dart';

void main() {
  final button = find.byKey(const ValueKey('shelf-button'));

  Future<void> press(WidgetTester tester) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// A work's page on a phone with no server paired, with the app's own services behind it. [serverId] is the id a
  /// work keeps from a server that has since been forgotten.
  Future<void> alone(
    WidgetTester tester, {
    WorkDetails details = const WorkDetails(),
    int? serverId,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: FakeServer().factory,
      );
      await c.load();
      return c;
    }))!;
    final lib = MemoryLibrary();
    final w = await lib.addWork(
      const WorkDraft(title: 'Walden', kind: WorkKind.book),
    );
    if (serverId != null) await lib.setWorkServerId(w.id, serverId);
    await lib.setWorkDetails(w.id, details);
    await tester.pumpWidget(
      DetailsScope(
        source: PairedWorkDetails(controller),
        child: WorkEditScope(
          service: PairedWorkEdit(controller),
          child: MaterialApp(
            home: WorkScreen(store: lib, workId: w.id, picker: NoPicker()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'with no server a work with nothing recorded has no Status button '
    'to open an empty sheet',
    (tester) async {
      await alone(tester);
      expect(find.text('Walden'), findsWidgets);
      expect(button, findsNothing);
    },
  );

  testWidgets('with no server a work with a finished read still shows it', (
    tester,
  ) async {
    await alone(
      tester,
      details: const WorkDetails(
        reads: [
          ReadEntry(
            startedAt: '2025-01-02',
            finishedAt: '2025-02-03',
            outcome: 'finished',
          ),
        ],
      ),
    );
    await press(tester);
    expect(find.text('Finished once.'), findsOneWidget);
    expect(find.text('3 February 2025'), findsOneWidget);
    expect(find.textContaining('server'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('a work kept from a server that was forgotten offers no choice '
      'that would do nothing', (tester) async {
    await alone(
      tester,
      serverId: 3,
      details: const WorkDetails(status: 'paused', progress: 40),
    );
    await press(tester);
    expect(find.textContaining('Status · Paused'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.textContaining('server'), findsNothing);
  });

  testWidgets(
    'a paired phone says a work not yet synced can be changed once it '
    'is, and does not ask it to pair',
    (tester) async {
      await WorkPageRig.open(tester, synced: false);
      await press(tester);
      expect(
        find.textContaining('The shelf is kept on your server once'),
        findsOneWidget,
      );
      expect(find.textContaining('Pair this phone'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
    },
  );
}
