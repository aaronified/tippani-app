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
import 'package:tippani/screens/listen/abs_book_screen.dart';
import 'package:tippani/screens/listen/continue_row.dart';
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

/// An audiobook's one home is its work's page (ADR-0114): Listen there plays, the audiobook tile opens the Audiobookshelf
/// page, and a list of audiobooks opens the work.
void main() {
  late FakeAbs server;
  late FakeListenBackend backend;
  late ListenKit kit;
  late MemoryLibrary library;
  late MemoryEditionStore editions;
  late Work story;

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
    backend.reportOnPlay = snapshotOf();
    library = MemoryLibrary();
    editions = MemoryEditionStore();
    story = await library.addWork(const WorkDraft(title: 'The Human Story'));
  });

  Future<void> link() => editions.put(
    Edition(
      workId: story.id,
      type: EditionType.audio,
      sourceId: 'abs',
      remoteId: 'li-1',
    ),
  );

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
            home: Builder(
              builder: (context) => Scaffold(
                body: ListView(
                  children: [
                    ContinueListeningRow(kit: kit),
                    TextButton(
                      onPressed: () => showWorkSheet<void>(
                        context,
                        store: library,
                        workId: story.id,
                        picker: _Picker(),
                      ),
                      child: Text('Open ${story.title}'),
                    ),
                  ],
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

  Future<void> openWorkPage(WidgetTester t) async {
    await link();
    await openApp(t);
    await t.tap(find.text('Open The Human Story'));
    await t.pumpAndSettle();
  }

  String playedItem() =>
      backend.calls.firstWhere((c) => c.$1 == 'play').$2!['itemId']! as String;

  testWidgets('Listen on the work page starts the book and shows the player', (
    t,
  ) async {
    await openWorkPage(t);
    await t.tap(find.byKey(const ValueKey('work-play')));
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(find.byType(AbsBookScreen), findsNothing);
    expect(playedItem(), 'li-1');
  });

  testWidgets('a book that is already playing is not started again', (t) async {
    await openWorkPage(t);
    backend.push(snapshotOf());
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const ValueKey('work-play')));
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(backend.methods, isNot(contains('play')));
  });

  testWidgets('the audiobook tile still opens the Audiobookshelf page', (
    t,
  ) async {
    await openWorkPage(t);
    await t.tap(find.byTooltip('Audiobook · Stream only'));
    await t.pumpAndSettle();
    expect(find.byType(AbsBookScreen), findsOneWidget);
    expect(find.text('Derek Perkins'), findsOneWidget);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(backend.methods, isNot(contains('play')));
  });

  testWidgets('a Continue tile opens the work page when the book is linked', (
    t,
  ) async {
    await link();
    await openApp(t);
    await t.tap(find.text('Sapiens'));
    await t.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);
    expect(find.text('The Human Story'), findsWidgets);
    expect(find.byType(AbsBookScreen), findsNothing);
  });

  testWidgets('a Continue tile opens the Audiobookshelf page with no work', (
    t,
  ) async {
    await openApp(t);
    await t.tap(find.text('Sapiens'));
    await t.pumpAndSettle();
    expect(find.byType(AbsBookScreen), findsOneWidget);
    expect(find.byType(WorkScreen), findsNothing);
  });

  testWidgets('Resume on the Audiobookshelf page plays the same way', (
    t,
  ) async {
    await openApp(t);
    await t.tap(find.text('Sapiens'));
    await t.pumpAndSettle();
    await t.tap(find.text('Resume at 0:30'));
    await t.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(playedItem(), 'li-1');
  });
}
