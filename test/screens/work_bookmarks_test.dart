import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/imports/import_service.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/screens/imports_waiting_card.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_checks.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

Map<String, Object?> clip({
  String uuid = 'u1',
  String itemId = 'li-1',
  String state = 'transcribed',
  String words = 'Fiction has enabled us.',
  double at = 4142.4,
}) => {
  'uuid': uuid,
  'itemId': itemId,
  'bookTitle': 'Sapiens',
  'author': 'Harari',
  'positionSeconds': at,
  'chapterTitle': 'Chapter 2',
  'state': state,
  'transcript': words,
  'hasClip': true,
  'absSynced': true,
  'clipStartSeconds': at - 90,
  'clipSeconds': 120.0,
  'sentences': words.isEmpty
      ? []
      : [
          {'text': words, 'start': 0, 'end': 120},
        ],
};

void main() {
  late FakeListenBackend backend;
  late MemoryLibrary library;
  late MemoryEditionStore editions;
  late FakeImports imports;
  late ListenKit kit;
  late Work work;
  var opened = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    opened = 0;
    backend = FakeListenBackend();
    library = MemoryLibrary();
    editions = MemoryEditionStore();
    imports = FakeImports();
    work = await library.addWork(const WorkDraft(title: 'Sapiens'));
    await library.setWorkServerId(work.id, 3);
    await editions.put(
      Edition(
        workId: work.id,
        type: EditionType.audio,
        sourceId: 'abs',
        remoteId: 'li-1',
      ),
    );
    final abs = (await connectedAbs(FakeAbs(), connected: false)).account;
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(
        player: player,
        library: library,
        workIdOf: (id) async => (await editions.byRemote('abs', id))?.workId,
      ),
    );
  });

  Future<void> open(WidgetTester t, List<Map<String, Object?>> clips) async {
    backend.bookmarkList = clips;
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ImportsScope(
          service: imports,
          open: (_) => opened++,
          child: ListenScope(
            kit: kit,
            editions: editions,
            child: MaterialApp(
              home: WorkScreen(
                store: library,
                workId: work.id,
                picker: _Picker(),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  group('the clips of a work, on its page', () {
    testWidgets('a work with no clip to add shows none of it', (t) async {
      await open(t, []);
      expect(find.text('Waiting for words'), findsNothing);
      expect(find.text('Ready'), findsNothing);
    });

    testWidgets('a ready clip shows its time, chapter and first words', (
      t,
    ) async {
      await open(t, [clip()]);
      expect(find.text('Fiction has enabled us.'), findsOneWidget);
      expect(find.text('1:09:02 · Chapter 2'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
    });

    testWidgets(
      'a clip with no words yet says so, and opening the page asks for them',
      (t) async {
        await open(t, [clip(state: 'clipped', words: '')]);
        expect(find.text('Waiting for words'), findsOneWidget);
        expect(find.text('Pending'), findsOneWidget);
        expect(backend.methods, contains('transcribePending'));
      },
    );

    for (final (what, bounds, error) in [
      ('still being recorded', false, null),
      ('with no audio to make a clip from', false, 'no_audio'),
      ('whose words failed', true, 'no_speech'),
    ]) {
      testWidgets('a clip $what opens, takes words and shows them', (t) async {
        final r = {
          ...clip(state: bounds ? 'clipped' : 'pending', words: ''),
          'transcript': null,
          'transcribeError': ?error,
          'hasClip': bounds,
          if (!bounds) 'clipStartSeconds': null,
          if (!bounds) 'clipSeconds': null,
        };
        await open(t, [r]);
        await t.tap(find.text('Waiting for words'));
        await t.pumpAndSettle();
        await t.tap(find.text('Type them yourself'));
        await t.pump();
        await t.enterText(find.byKey(const Key('edit-words')), 'My own words.');
        await t.tap(find.byKey(const Key('save-words')));
        await t.pump();
        final typed = backend.calls.lastWhere((c) => c.$1 == 'setTranscript');
        // the phone answers with the row as it now is
        backend.pushBookmarks([
          {...r, 'transcript': typed.$2!['transcript']},
        ]);
        await t.pumpAndSettle();
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.byType(WorkScreen), findsOneWidget);
        expect(find.text('My own words.'), findsOneWidget);
        expect(find.text('Ready'), findsOneWidget);
        expect(find.text('Waiting for words'), findsNothing);
      });
    }

    testWidgets('a clip of another book is not here', (t) async {
      await open(t, [clip(itemId: 'someone-else')]);
      expect(find.text('Ready'), findsNothing);
    });

    testWidgets('a clip already added is not here', (t) async {
      await open(t, [clip(state: 'queued')]);
      expect(find.text('Ready'), findsNothing);
    });

    testWidgets('two show, the rest are behind N more', (t) async {
      await open(t, [
        clip(uuid: 'a', words: 'First words.', at: 100),
        clip(uuid: 'b', words: 'Second words.', at: 5000),
        clip(uuid: 'c', words: 'Third words.', at: 9000),
      ]);
      expect(find.text('First words.'), findsOneWidget);
      expect(find.text('Third words.'), findsNothing);
      await t.tap(find.text('1 more'));
      await t.pumpAndSettle();
      expect(find.text('Third words.'), findsOneWidget);
    });

    testWidgets(
      'pressing a clip, tuning and adding it makes a quote on this page',
      (t) async {
        await open(t, [clip()]);
        await t.tap(find.text('Fiction has enabled us.'));
        await t.pumpAndSettle();
        await t.tap(find.text('Add to annotations'));
        await t.pumpAndSettle();
        // the native side marks the clip done; back on the work the quote is an ordinary one and the clip's row is gone
        expect(backend.methods, contains('markQueued'));
        backend.pushBookmarks([clip(state: 'queued')]);
        await t.pumpAndSettle();
        expect(find.byType(WorkScreen), findsOneWidget);
        expect((await library.quotes(workId: work.id)), hasLength(1));
        expect(find.text('Fiction has enabled us.'), findsOneWidget);
        expect(find.text('Ready'), findsNothing);
      },
    );

    // #402: what the phone leaves for a book synced to Audiobookshelf once it has written the words
    testWidgets('a clip the phone has titled is here, and is added once', (
      t,
    ) async {
      await open(t, [clip(state: 'titled')]);
      expect(find.text('Ready'), findsOneWidget);
      await t.tap(find.text('Fiction has enabled us.'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add to annotations'));
      await t.pumpAndSettle();
      expect(backend.methods, contains('markQueued'));
      backend.pushBookmarks([clip(state: 'queued')]);
      await t.pumpAndSettle();
      expect((await library.quotes(workId: work.id)), hasLength(1));
      expect(find.text('Ready'), findsNothing);
    });

    testWidgets('a quote made from a clip has Tune in its menu, and it saves', (
      t,
    ) async {
      final q = await library.addQuote(
        QuoteDraft(
          workId: work.id,
          text: 'Old words.',
          audio: const QuoteAudio(start: 4100, end: 4150, itemId: 'li-1'),
        ),
      );
      await open(t, [clip(state: 'queued')]);
      await t.tap(find.byTooltip('More for this quote').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Tune'));
      await t.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      final now = (await library.quotes(workId: work.id)).single;
      expect(now.id, q.id);
      expect(now.text, 'Fiction has enabled us.');
    });

    testWidgets('an ordinary quote has no Tune', (t) async {
      await library.addQuote(QuoteDraft(workId: work.id, text: 'Plain words.'));
      await open(t, [clip(state: 'queued')]);
      await t.tap(find.byTooltip('More for this quote').first);
      await t.pumpAndSettle();
      expect(find.text('Tune'), findsNothing);
    });
  });

  group('pending imports for this work', () {
    StagedWork joining(int target, int quotes) => StagedWork(
      id: 1,
      batchId: 1,
      kind: 'movie',
      title: 'Sapiens',
      author: '',
      year: 0,
      quotes: quotes,
      targetId: target,
      targetTitle: 'Sapiens',
      targetYear: 0,
      ambiguous: false,
      pinned: false,
    );

    testWidgets('a work with one waiting has a button with the count', (
      t,
    ) async {
      imports.staging = Staging(
        pending: 5,
        batches: const [],
        works: [joining(3, 2), joining(99, 3)],
        quotes: const [],
        total: 5,
      );
      await open(t, []);
      expect(find.text('2 pending imports for this work'), findsOneWidget);
      await t.tap(find.text('Review'));
      expect(opened, 1);
    });

    testWidgets('a work with none has no button, whatever else waits', (
      t,
    ) async {
      imports.staging = Staging(
        pending: 3,
        batches: const [],
        works: [joining(99, 3)],
        quotes: const [],
        total: 3,
      );
      await open(t, []);
      expect(find.textContaining('pending import'), findsNothing);
      expect(find.text('Review'), findsNothing);
    });
  });
}
