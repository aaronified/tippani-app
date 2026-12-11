import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/imports_waiting_card.dart';
import 'package:tippani/screens/listen/bookmarks_screen.dart';
import 'package:tippani/screens/listen/bookmarks_waiting_row.dart';
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/fake_checks.dart';

Map<String, Object?> bm({
  String uuid = 'u1',
  String state = 'clipped',
  String transcript = '',
  bool hasClip = true,
  String? error,
}) => {
  'uuid': uuid,
  'itemId': 'li-1',
  'bookTitle': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'isbn': '',
  'asin': 'B00ICN066A',
  'language': 'English',
  'positionSeconds': 13330.4,
  'chapterTitle': 'Chapter 14',
  'createdAt': DateTime.utc(2026, 11, 28, 14, 5).millisecondsSinceEpoch,
  'state': state,
  'transcript': transcript,
  'hasClip': hasClip,
  'transcribeError': error,
  'absSynced': true,
};

void main() {
  late FakeListenBackend backend;
  late FakeImports imports;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    imports = FakeImports();
    final abs = (await connectedAbs(FakeAbs(), connected: false)).account;
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(player: player, imports: imports),
    );
    await kit.prefs.load();
    backend.calls.clear();
  });

  Future<void> show(WidgetTester t, Widget screen) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          child: MaterialApp(home: screen),
        ),
      ),
    );
  }

  Future<void> push(WidgetTester t, List<Object?> list) async {
    backend.pushBookmarks(list);
    await t.pump();
    await t.pump();
  }

  group('a bookmark from the native side', () {
    test('is read with its stage and words', () {
      final b = BookmarkClip.fromMap(
        bm(state: 'transcribed', transcript: 'A line'),
      )!;
      expect(b.stage, BookmarkStage.transcribed);
      expect(b.hasWords, isTrue);
      expect(b.waitingForWords, isFalse);
      expect(b.position, closeTo(13330.4, 1e-9));
      expect(BookmarkClip.fromMap({'uuid': ''}), isNull);
      expect(BookmarkClip.listFrom([bm(), 'junk']), hasLength(1));
    });

    test('pending and clipped are waiting for words', () {
      expect(
        BookmarkClip.fromMap(bm(state: 'pending'))!.waitingForWords,
        isTrue,
      );
      expect(
        BookmarkClip.fromMap(bm(state: 'clipped'))!.waitingForWords,
        isTrue,
      );
      expect(
        BookmarkClip.fromMap(bm(state: 'queued'))!.waitingForWords,
        isFalse,
      );
    });

    test('a transcribe answer is read, with why it stopped', () {
      final o = TranscribeOutcome.fromMap({
        'done': 2,
        'left': 1,
        'refused': 'battery',
      });
      expect((o.done, o.left, o.refused), (2, 1, 'battery'));
      expect(TranscribeOutcome.fromMap('x').done, 0);
    });
  });

  group('the one-quote file', () {
    test(
      'names the book, the moment and the chapter, and says where it came from',
      () {
        final b = BookmarkClip.fromMap(
          bm(state: 'transcribed', transcript: 'It was the best of times.'),
        )!;
        final md = BookmarkPipeline.markdownFor(b);
        expect(md, contains('title: Sapiens'));
        expect(md, contains('> It was the best of times.'));
        expect(md, contains('3:42:10 · Chapter 14'));
        expect(md, contains('From an audiobook bookmark'));
        expect(md, contains('bookmark'));
      },
    );

    test('uses the library\'s own title when the work is mirrored', () {
      final b = BookmarkClip.fromMap(
        bm(state: 'transcribed', transcript: 'x'),
      )!;
      expect(
        BookmarkPipeline.markdownFor(
          b,
          title: 'Sapiens: A Brief History',
          author: 'Harari',
        ),
        contains('title: Sapiens: A Brief History'),
      );
    });

    test('times read as a clock', () {
      expect(BookmarkPipeline.where(13330.4), '3:42:10');
      expect(BookmarkPipeline.where(95), '1:35');
      expect(BookmarkPipeline.where(-3), '0:00');
    });
  });

  group('the pipeline', () {
    testWidgets('queues each finished bookmark once, under its own file name', (
      t,
    ) async {
      await show(t, const SizedBox());
      await push(t, [
        bm(uuid: 'a', state: 'transcribed', transcript: 'First'),
        bm(uuid: 'b', state: 'clipped'),
        bm(uuid: 'c', state: 'queued', transcript: 'Old'),
      ]);
      final n = await kit.bookmarks!.sendTranscribed();
      expect(n, 1);
      expect([for (final q in imports.queuedOnce) q.$1], ['bookmark-a.md']);
      expect(backend.calls.last.$1, 'markQueued');
      expect(backend.calls.last.$2, {'uuid': 'a'});
    });

    testWidgets('a failure keeps the words and stops', (t) async {
      await show(t, const SizedBox());
      imports.fail = const ServerException('down');
      await push(t, [bm(uuid: 'a', state: 'transcribed', transcript: 'First')]);
      await expectLater(
        kit.bookmarks!.sendTranscribed(),
        throwsA(isA<ServerException>()),
      );
      expect(backend.methods.where((m) => m == 'markQueued'), isEmpty);
    });
  });

  group('Pending imports: the waiting row', () {
    testWidgets('says how many wait and puts words to them on opening', (
      t,
    ) async {
      backend.bookmarkList = [bm(), bm(uuid: 'u2')];
      backend.transcribeResult = {'done': 0, 'left': 2, 'refused': 'battery'};
      var queued = 0;
      await show(
        t,
        Scaffold(body: BookmarksWaitingRow(onQueued: () => queued++)),
      );
      await push(t, [bm(), bm(uuid: 'u2')]);
      await t.pumpAndSettle();
      expect(
        find.textContaining('2 audiobook bookmarks waiting'),
        findsOneWidget,
      );
      expect(backend.methods, contains('transcribePending'));
      expect(find.textContaining('below 15%'), findsOneWidget);
      expect(queued, 0);
    });

    testWidgets('finished words are queued and the screen told', (t) async {
      backend.bookmarkList = [bm(state: 'transcribed', transcript: 'Words')];
      var queued = 0;
      await show(
        t,
        Scaffold(body: BookmarksWaitingRow(onQueued: () => queued++)),
      );
      await push(t, [bm(state: 'transcribed', transcript: 'Words')]);
      await t.pumpAndSettle();
      expect([for (final q in imports.queuedOnce) q.$1], ['bookmark-u1.md']);
      expect(queued, 1);
    });

    testWidgets('is nothing when nothing waits', (t) async {
      await show(t, const Scaffold(body: BookmarksWaitingRow()));
      await t.pumpAndSettle();
      expect(find.textContaining('waiting'), findsNothing);
    });

    testWidgets('Put words to them now runs it again', (t) async {
      backend.bookmarkList = [bm()];
      await show(t, const Scaffold(body: BookmarksWaitingRow()));
      await push(t, [bm()]);
      await t.pumpAndSettle();
      final before = backend.methods
          .where((m) => m == 'transcribePending')
          .length;
      await t.tap(find.text('Put words to them now'));
      await t.pumpAndSettle();
      expect(
        backend.methods.where((m) => m == 'transcribePending').length,
        before + 1,
      );
    });
  });

  test('every reason transcription stops has words', () {
    for (final why in ['battery', 'playing', 'thermal', 'no_engine', 'x']) {
      expect(transcribeRefusalToken(why), startsWith('app.listen.'));
    }
  });

  group('the bookmarks and Import and checks lead to each other', () {
    testWidgets('the imports page links to the bookmarks screen', (t) async {
      backend.bookmarkList = [bm(state: 'transcribed', transcript: 'Words')];
      await show(
        t,
        ChecksScreen(
          imports: imports,
          checks: FakeChecks(),
          library: null,
          picker: FakePicker(),
        ),
      );
      await push(t, [bm(state: 'transcribed', transcript: 'Words')]);
      await t.pumpAndSettle();
      await t.tap(find.text('Bookmarks (1)'));
      await t.pumpAndSettle();
      expect(find.byType(BookmarksScreen), findsOneWidget);
    });

    testWidgets('the bookmarks screen links to Import and checks', (t) async {
      backend.bookmarkList = [bm()];
      var opened = 0;
      await t.binding.setSurfaceSize(const Size(800, 2200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: ListenScope(
            kit: kit,
            editions: null,
            child: ImportsScope(
              service: imports,
              open: (_) => opened++,
              child: MaterialApp(home: BookmarksScreen(kit: kit)),
            ),
          ),
        ),
      );
      await push(t, [bm()]);
      await t.pumpAndSettle();
      await t.tap(find.text('Import and checks'));
      expect(opened, 1);
    });
  });

  group('Import and checks: the Imports tab', () {
    testWidgets(
      'shows the bookmarks waiting for words even when no imported quote waits',
      (t) async {
        backend.bookmarkList = [bm()];
        backend.transcribeResult = {'done': 0, 'left': 1, 'refused': null};
        await show(
          t,
          ChecksScreen(
            imports: imports,
            checks: FakeChecks(),
            library: null,
            picker: FakePicker(),
          ),
        );
        await push(t, [bm(error: 'no_recogniser')]);
        await t.pumpAndSettle();
        expect(
          find.textContaining('1 audiobook bookmarks waiting'),
          findsOneWidget,
        );
        expect(
          find.textContaining('no speech recognition service'),
          findsOneWidget,
        );
        // nothing imported waits, so the card for quotes to okay is not there: the bookmark's card is the way in
        expect(find.textContaining('waiting for you to okay'), findsNothing);
      },
    );

    Future<void> showWaiting(WidgetTester t, String error) async {
      backend.bookmarkList = [bm()];
      backend.transcribeResult = {'done': 0, 'left': 1, 'refused': null};
      await show(
        t,
        ChecksScreen(
          imports: imports,
          checks: FakeChecks(),
          library: null,
          picker: FakePicker(),
        ),
      );
      await push(t, [bm(error: error)]);
      await t.pumpAndSettle();
    }

    testWidgets(
      'a missing speech model offers online recognition in one tap, and tries again',
      (t) async {
        await showWaiting(t, 'language');
        expect(find.text('Open voice settings'), findsOneWidget);
        expect(kit.prefs.allowOnlineSpeech, isFalse);
        final before = backend.methods
            .where((m) => m == 'transcribePending')
            .length;
        await t.tap(find.text('Allow online speech recognition'));
        await t.pumpAndSettle();
        expect(kit.prefs.allowOnlineSpeech, isTrue);
        final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
        expect(sent['allowOnlineSpeech'], isTrue);
        expect(
          backend.methods.where((m) => m == 'transcribePending').length,
          greaterThan(before),
        );
      },
    );

    testWidgets('the voice settings button opens the phone\'s voice settings', (
      t,
    ) async {
      await showWaiting(t, 'online_not_allowed');
      await t.tap(find.text('Open voice settings'));
      await t.pumpAndSettle();
      expect(backend.methods, contains('openVoiceSettings'));
    });

    testWidgets(
      'no speech buttons when the reason is something they cannot fix',
      (t) async {
        await showWaiting(t, 'no_speech');
        expect(find.text('Open voice settings'), findsNothing);
        expect(find.text('Allow online speech recognition'), findsNothing);
      },
    );

    testWidgets('online already allowed: only the voice settings button', (
      t,
    ) async {
      await kit.prefs.setAllowOnlineSpeech(true);
      await showWaiting(t, 'language');
      expect(find.text('Open voice settings'), findsOneWidget);
      expect(find.text('Allow online speech recognition'), findsNothing);
    });
  });

  group('the Bookmarks page', () {
    testWidgets('lists each with where it has got to', (t) async {
      await show(t, BookmarksScreen(kit: kit));
      await push(t, [
        bm(state: 'clipped'),
        bm(uuid: 'b', state: 'queued', transcript: 'A line from the book'),
      ]);
      expect(find.text('Bookmarks (2)'), findsOneWidget);
      expect(find.text('Clip saved. Waiting for its words.'), findsOneWidget);
      expect(find.text('In Pending imports.'), findsOneWidget);
      expect(find.text('A line from the book'), findsOneWidget);
    });

    testWidgets('says why a clip has no words, not only that it waits', (
      t,
    ) async {
      await show(t, BookmarksScreen(kit: kit));
      await push(t, [bm(state: 'clipped', error: 'online_not_allowed')]);
      expect(
        find.textContaining('can only recognise speech online'),
        findsOneWidget,
      );
      expect(find.textContaining('could not be made yet'), findsNothing);
    });

    testWidgets('deleting the clip and words asks first', (t) async {
      await show(t, BookmarksScreen(kit: kit));
      await push(t, [bm(state: 'transcribed', transcript: 'Words')]);
      await t.tap(find.byTooltip('Delete clip and words'));
      await t.pumpAndSettle();
      expect(find.textContaining('The bookmark itself stays'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'deleteClip');
      expect(backend.calls.last.$2, {'uuid': 'u1'});
    });

    testWidgets('says so when there are none', (t) async {
      await show(t, BookmarksScreen(kit: kit));
      expect(find.textContaining('No audiobook bookmarks yet'), findsOneWidget);
    });

    test('every stage has words', () {
      for (final s in BookmarkStage.values) {
        expect(bookmarkStageToken(s), startsWith('app.listen.'));
      }
    });
  });

  group('widget settings', () {
    testWidgets('start in colour, and the monochrome choice is sent', (
      t,
    ) async {
      await show(t, ListenSettingsScreen(kit: kit));
      expect(kit.prefs.widgetMonochrome, isFalse);
      await t.tap(find.text('Transparent monochrome widgets'));
      await t.pumpAndSettle();
      expect(kit.prefs.widgetMonochrome, isTrue);
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['widgetMonochrome'], isTrue);
    });
  });

  group('bookmark settings', () {
    testWidgets(
      'start at 90 s before, 30 s after, online speech off, and are sent',
      (t) async {
        await show(t, ListenSettingsScreen(kit: kit));
        expect((kit.prefs.windowBefore, kit.prefs.windowAfter), (90, 30));
        expect(kit.prefs.allowOnlineSpeech, isFalse);
        await t.tap(find.text('Allow online speech recognition'));
        await t.pumpAndSettle();
        final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
        expect(sent['allowOnlineSpeech'], isTrue);
        expect(sent['bookmarkWindowBeforeSeconds'], 90);
        expect(sent['bookmarkWindowAfterSeconds'], 30);
      },
    );
  });
}
