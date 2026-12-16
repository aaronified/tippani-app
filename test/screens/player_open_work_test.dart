import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/continue_row.dart';
import 'package:tippani/screens/listen/floating_player.dart';
import 'package:tippani/screens/listen/mini_player.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

/// The book icon in the full-screen player: it closes the player, keeps the book playing, and shows the page of the work
/// the audiobook belongs to.
void main() {
  late FakeAbs server;
  late FakeListenBackend backend;
  late ListenKit kit;
  late MemoryLibrary library;
  late MemoryEditionStore editions;
  late Work story, other;
  final navigator = GlobalKey<NavigatorState>();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeAbs();
    backend = FakeListenBackend();
    final connected = await connectedAbs(server, account: 'phone');
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
    backend.calls.clear();
    library = MemoryLibrary();
    editions = MemoryEditionStore();
    story = await library.addWork(const WorkDraft(title: 'The Human Story'));
    other = await library.addWork(const WorkDraft(title: 'Another Book'));
  });

  Future<void> link() => editions.put(
    Edition(
      workId: story.id,
      type: EditionType.audio,
      sourceId: 'abs',
      remoteId: 'li-1',
    ),
  );

  /// A home page with the Continue row, an "Open ..." button for each work, and a "Now playing" button standing over
  /// every page, which opens the full-screen player as the mini player or the notification does.
  Future<void> openApp(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: editions,
          openWork: (c, id) => showWorkSheet<void>(
            c,
            store: library,
            workId: id,
            picker: _Picker(),
          ),
          child: MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => Stack(
              children: [
                child!,
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => openPlayer(navigator.currentContext!, kit),
                    child: const Text('Now playing'),
                  ),
                ),
              ],
            ),
            home: Builder(
              builder: (context) => FloatingPlayer(
                kit: kit,
                child: Scaffold(
                  body: ListView(
                    children: [
                      ContinueListeningRow(kit: kit),
                      for (final w in [story, other])
                        TextButton(
                          onPressed: () => showWorkSheet<void>(
                            context,
                            store: library,
                            workId: w.id,
                            picker: _Picker(),
                          ),
                          child: Text('Open ${w.title}'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Future<void> playing(WidgetTester t) async {
    backend.push(snapshotOf());
    await t.pump();
    await t.pump();
  }

  testWidgets(
    'from the work page: the player closes, and that page stays the only one',
    (t) async {
      await link();
      await openApp(t);
      await t.tap(find.text('Open The Human Story'));
      await t.pumpAndSettle();
      await playing(t);
      await t.tap(find.text('Now playing'));
      await t.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('player-work')));
      await t.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.byType(WorkScreen), findsOneWidget);
      expect(find.text('The Human Story'), findsWidgets);
      expect(backend.methods, isNot(contains('pause')));
      expect(kit.player.state, isNotNull);
      expect(kit.player.playing, isTrue);
      // Back returns to the page the work was opened from, with the book still playing
      await t.tapAt(const Offset(210, 20));
      await t.pumpAndSettle();
      expect(find.byType(WorkScreen), findsNothing);
      expect(find.byType(MiniPlayer), findsOneWidget);
    },
  );

  testWidgets('from Continue: the work page opens on top, the book plays on', (
    t,
  ) async {
    await link();
    await openApp(t);
    await t.tap(find.text('Sapiens'));
    await t.pumpAndSettle();
    await t.tap(find.text('Resume at 0:30'));
    await playing(t);
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('player-work')));
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(WorkScreen), findsOneWidget);
    expect(backend.methods, isNot(contains('pause')));
    expect(kit.player.playing, isTrue);
    // Back: the work page goes, and the reader is on the book's page they came from
    await t.tapAt(const Offset(210, 20));
    await t.pumpAndSettle();
    expect(find.byType(WorkScreen), findsNothing);
    expect(find.text('Open the player'), findsOneWidget);
  });

  testWidgets('over another work page: the linked work opens on top of it', (
    t,
  ) async {
    await link();
    await openApp(t);
    await t.tap(find.text('Open Another Book'));
    await t.pumpAndSettle();
    await playing(t);
    await t.tap(find.text('Now playing'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('player-work')));
    await t.pumpAndSettle();
    expect(find.byType(WorkScreen), findsNWidgets(2));
    expect(find.text('The Human Story'), findsWidgets);
  });

  testWidgets('a book linked to no work has no book icon', (t) async {
    await openApp(t);
    await playing(t);
    await t.tap(find.text('Now playing'));
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('player-work')), findsNothing);
    // the rest of the top row is still there
    expect(find.byKey(const ValueKey('player-more')), findsOneWidget);
  });

  testWidgets('the icon is a 48 px target named for what it does', (t) async {
    await link();
    await openApp(t);
    await playing(t);
    await t.tap(find.text('Now playing'));
    await t.pumpAndSettle();
    expect(
      t.getSize(find.byKey(const ValueKey('player-work'))),
      const Size(48, 48),
    );
    expect(find.byTooltip("Open the book's page"), findsOneWidget);
  });
}
