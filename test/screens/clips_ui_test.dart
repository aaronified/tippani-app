import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/listen/bookmarks_screen.dart'
    show bookmarkStageToken;
import 'package:tippani/screens/libraries_screen.dart';
import 'package:tippani/screens/listen/work_bookmarks.dart'
    show transcribeRefusalToken;
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/screens/settings/clips_page.dart';
import 'package:tippani/screens/settings/look_page.dart';
import 'package:tippani/screens/settings/settings_doors.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/material_surface.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';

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
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    final abs = (await connectedAbs(FakeAbs(), connected: false)).account;
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(player: player),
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

  test('every reason transcription stops has words', () {
    for (final why in ['battery', 'playing', 'thermal', 'no_engine', 'x']) {
      expect(transcribeRefusalToken(why), startsWith('app.listen.'));
    }
  });

  group('the Bookmarks page', () {
    testWidgets('lists each with where it has got to', (t) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
      await push(t, [
        bm(state: 'clipped'),
        bm(uuid: 'b', state: 'queued', transcript: 'A line from the book'),
      ]);
      expect(find.text('Bookmarks'), findsOneWidget); // the tab
      expect(find.text('2'), findsOneWidget); // its count
      expect(find.text('Clip saved. Writing out its words.'), findsOneWidget);
      expect(find.text('Added as a quote.'), findsOneWidget);
      expect(find.text('A line from the book'), findsOneWidget);
    });

    testWidgets(
      'one whose words the phone has sent to the server still waits to '
      'be added',
      (t) async {
        await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
        await push(t, [
          bm(state: 'titled', transcript: 'A line from the book'),
        ]);
        expect(find.text('Words ready to add to annotations.'), findsOneWidget);
        expect(find.textContaining('Done'), findsNothing);
      },
    );

    testWidgets('says why a clip has no words, not only that it waits', (
      t,
    ) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
      await push(t, [bm(state: 'clipped', error: 'online_not_allowed')]);
      expect(
        find.textContaining('can only recognise speech online'),
        findsOneWidget,
      );
      expect(find.textContaining('could not be made yet'), findsNothing);
    });

    testWidgets('deleting the clip and words asks first', (t) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
      await push(t, [bm(state: 'transcribed', transcript: 'Words')]);
      await t.tap(find.byTooltip('More actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete clip and words'));
      await t.pumpAndSettle();
      expect(find.textContaining('The bookmark itself stays'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'deleteClip');
      expect(backend.calls.last.$2, {'uuid': 'u1'});
    });

    testWidgets('one whose clip is still being recorded can be deleted too', (
      t,
    ) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
      await push(t, [bm(state: 'pending', hasClip: false)]);
      expect(find.text('Saved. Recording its clip.'), findsOneWidget);
      await t.tap(find.byTooltip('More actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete clip and words'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'deleteClip');
      expect(backend.calls.last.$2, {'uuid': 'u1'});
    });

    testWidgets(
      'each is a card with its glyph, book and menu on one line, and no bin on show',
      (t) async {
        await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
        await push(t, [
          bm(state: 'transcribed', transcript: 'Words'),
          bm(uuid: 'b', state: 'queued', transcript: 'More words'),
        ]);
        expect(find.byType(SurfaceCard), findsNWidgets(2));
        final title = t.getCenter(find.text('Sapiens').first).dy;
        expect(
          t.getCenter(find.byIcon(Ti.bookmark).first).dy,
          moreOrLessEquals(title, epsilon: 2),
        );
        expect(
          t.getCenter(find.byTooltip('More actions').first).dy,
          moreOrLessEquals(title, epsilon: 2),
        );
        expect(find.byIcon(Ti.trash), findsNothing);
      },
    );

    testWidgets('are a tab of Import and checks, right after Pending import', (
      t,
    ) async {
      await show(t, const ChecksScreen());
      await push(t, [bm()]);
      final tabs = t
          .widgetList<Tab>(find.byType(Tab))
          .map((w) => (w.child as Row).children.first)
          .map((w) => (w as Text).data)
          .toList();
      expect(tabs.take(2), ['Pending import', 'Bookmarks']);
      await t.tap(find.text('Bookmarks'));
      await t.pumpAndSettle();
      expect(find.text('Sapiens'), findsOneWidget);
    });

    testWidgets('the Audiobooks and voice row opens that same tab', (t) async {
      await show(t, Scaffold(body: AbsEntries(kit: kit)));
      await push(t, [bm()]);
      await t.tap(find.text('Bookmarks (1)'));
      await t.pumpAndSettle();
      expect(find.text('Import and checks'), findsOneWidget);
      expect(find.text('Sapiens'), findsOneWidget);
    });

    testWidgets('says so when there are none', (t) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks));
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
      // the home screen's widgets are part of how the app looks
      final store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      final controller = AppController(store);
      await controller.load();
      await show(
        t,
        LookPage(
          doors: SettingsDoors(
            controller: controller,
            harness: Harness.fake(store, controller: controller, listen: kit),
            onTakeTour: null,
          ),
        ),
      );
      expect(kit.prefs.widgetMonochrome, isFalse);
      await t.tap(find.text('See-through widgets'));
      await t.pumpAndSettle();
      expect(kit.prefs.widgetMonochrome, isTrue);
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['widgetMonochrome'], isTrue);
    });
  });

  group('playback settings', () {
    testWidgets(
      'say what they do when on: going back a few seconds and fading out are on to start with',
      (t) async {
        await show(t, ListenSettingsScreen(kit: kit));
        SwitchListTile row(String words) => t.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, words),
        );
        const rewind = 'Step back a little on resume';
        expect(row(rewind).value, isTrue);
        expect(row('Fade out before sleep').value, isTrue);
        await t.tap(find.text(rewind));
        await t.pumpAndSettle();
        expect(row(rewind).value, isFalse);
        expect(kit.prefs.disableAutoRewind, isTrue);
      },
    );
  });

  group('bookmark settings', () {
    testWidgets(
      'start at 90 s before, 30 s after, online speech off, and are sent',
      (t) async {
        await show(t, ClipsPage(kit: kit));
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
