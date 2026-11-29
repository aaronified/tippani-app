import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/abs_mirror.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/mirror/mirror_controller.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/abs_screen.dart';
import 'package:tippani/screens/listen/work_formats.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

void main() {
  late FakeAbs server;
  late MemoryLibrary library;
  late MemoryEditionStore editions;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAbs();
    library = MemoryLibrary();
    editions = MemoryEditionStore();
    final abs = AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: server.client,
    );
    await abs.signInWithPassword('https://abs.example', 'test', '1234');
    final player = ListenController(FakeListenBackend());
    final mirror = MirrorController(
      abs: abs,
      mirror: AbsMirror(library: library, editions: editions),
      editions: editions,
      scope: PreferenceScope(),
    );
    await mirror.load();
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope()),
      mirror: mirror,
    );
  });

  Future<void> show(WidgetTester t, Widget screen) async {
    await t.binding.setSurfaceSize(const Size(800, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: editions,
          child: MaterialApp(home: screen),
        ),
      ),
    );
  }

  group('the mirror section', () {
    testWidgets('nothing is mirrored until a library is ticked', (t) async {
      await show(t, AbsScreen(abs: kit.abs, kit: kit));
      await t.pumpAndSettle();
      expect(find.text('Mirror into your library'), findsOneWidget);
      expect(find.text('My Books'), findsOneWidget);
      expect(await library.works(), isEmpty);
    });

    testWidgets('ticking a library mirrors it and reports', (t) async {
      await show(t, AbsScreen(abs: kit.abs, kit: kit));
      await t.pumpAndSettle();
      await t.tap(find.byType(CheckboxListTile));
      await t.pumpAndSettle();
      expect((await library.works()).single.title, 'Sapiens');
      expect(kit.mirror!.chosen, ['lib-1']);
      expect(find.textContaining('Last run: 1 new'), findsOneWidget);
      expect(find.text('Undo the last run'), findsOneWidget);
    });

    testWidgets('undo asks first, then removes the works of the run', (
      t,
    ) async {
      await show(t, AbsScreen(abs: kit.abs, kit: kit));
      await t.pumpAndSettle();
      await t.tap(find.byType(CheckboxListTile));
      await t.pumpAndSettle();
      await t.tap(find.text('Undo the last run'));
      await t.pumpAndSettle();
      expect(await library.works(), hasLength(1));
      await t.tap(find.widgetWithText(FilledButton, 'Undo the last run'));
      await t.pumpAndSettle();
      expect(await library.works(), isEmpty);
      expect(find.text('Undone.'), findsOneWidget);
    });

    testWidgets('the choice is kept', (t) async {
      await kit.mirror!.choose('lib-1', true);
      final again = MirrorController(
        abs: kit.abs,
        mirror: AbsMirror(library: library, editions: editions),
        editions: editions,
        scope: PreferenceScope(),
      );
      await again.load();
      expect(again.chosen, ['lib-1']);
    });

    testWidgets('a run with nothing ticked or nobody signed in does nothing', (
      t,
    ) async {
      await kit.mirror!.run();
      expect(await library.works(), isEmpty);
      await kit.mirror!.choose('lib-1', true);
      await kit.abs.signOut();
      await kit.mirror!.run();
      expect(await library.works(), isEmpty);
    });
  });

  group('a work with an audiobook', () {
    testWidgets('offers Listen', (t) async {
      final w = await library.addWork(const WorkDraft(title: 'Sapiens'));
      await editions.put(
        Edition(
          workId: w.id,
          type: EditionType.audio,
          sourceId: 'abs',
          remoteId: 'li-1',
        ),
      );
      await show(t, Scaffold(body: WorkFormats(work: w, quotes: 4)));
      await t.pumpAndSettle();
      expect(find.text('Audiobook'), findsOneWidget);
      expect(find.text('Stream only'), findsOneWidget);
      expect(find.text('Quotes 4'), findsOneWidget);
      await t.tap(find.text('Audiobook'));
      await t.pumpAndSettle();
      expect(find.text('Resume at 0:30'), findsOneWidget);
    });

    testWidgets('says so when the source no longer has it', (t) async {
      final w = await library.addWork(const WorkDraft(title: 'Sapiens'));
      await editions.put(
        Edition(
          workId: w.id,
          type: EditionType.audio,
          sourceId: 'abs',
          remoteId: 'li-1',
          state: EditionState.missing,
        ),
      );
      await show(t, Scaffold(body: WorkFormats(work: w, quotes: 4)));
      await t.pumpAndSettle();
      expect(find.text('Not on server'), findsOneWidget);
    });

    testWidgets('a work with no edition shows only its quotes', (t) async {
      final w = await library.addWork(const WorkDraft(title: 'Plain'));
      await show(t, Scaffold(body: WorkFormats(work: w, quotes: 4)));
      await t.pumpAndSettle();
      expect(find.text('Audiobook'), findsNothing);
      expect(find.text('Quotes 4'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
    });
  });
}
