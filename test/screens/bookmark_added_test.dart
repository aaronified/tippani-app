import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/screens/listen/bookmark_portion_screen.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

// What a bookmark already added, or half added, says and offers (#403), used from its card and its own screen. The
// phone is the player's fake; the library is what the quotes are counted in.

final pressed = DateTime.utc(2026, 11, 28, 14, 5, 7, 250);

Map<String, Object?> row({
  String state = 'transcribed',
  bool bounds = true,
  String words = 'Fiction has enabled us.',
  String? error,
  bool hasClip = true,
}) => {
  'uuid': 'u1',
  'itemId': 'li-1',
  'bookTitle': 'Sapiens',
  'positionSeconds': 4142.4,
  'chapterTitle': 'Chapter 2',
  'createdAt': pressed.millisecondsSinceEpoch,
  'state': state,
  'transcript': words.isEmpty ? null : words,
  'transcribeError': ?error,
  'hasClip': hasClip,
  'absSynced': true,
  if (bounds) 'clipStartSeconds': 4052.0,
  if (bounds) 'clipSeconds': 120.0,
};

void main() {
  late FakeListenBackend backend;
  late MemoryLibrary library;
  late Work work;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    library = MemoryLibrary();
    work = await library.addWork(const WorkDraft(title: 'Sapiens'));
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(
        player: player,
        library: library,
        workIdOf: (id) async => work.id,
        absClient: abs.client,
      ),
    );
    await kit.prefs.load();
    backend.calls.clear();
  });

  /// The quote a press at [at] made, filed on [on] (the clip's own work when null).
  Future<Quote> written({DateTime? at, int? on}) => library.addQuote(
    QuoteDraft(
      workId: on ?? work.id,
      text: 'Fiction has enabled us.',
      notedAt: at ?? pressed,
      audio: const QuoteAudio(start: 4100, end: 4120, itemId: 'li-1'),
    ),
  );

  /// [screen] over the row the phone has.
  Future<void> show(
    WidgetTester t,
    Widget screen,
    Map<String, Object?> r,
  ) async {
    await t.binding.setSurfaceSize(const Size(800, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    backend.bookmarkList = [r];
    await kit.player.refreshBookmarks();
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
    await t.pumpAndSettle();
  }

  Widget portion() => BookmarkPortionScreen(kit: kit, uuid: 'u1');

  testWidgets('a clip with no bounds, added, says it is in the annotations', (
    t,
  ) async {
    await written();
    await show(t, portion(), row(state: 'queued', bounds: false));
    expect(find.text('Already in your annotations.'), findsOneWidget);
    expect(find.textContaining('Pending import'), findsNothing);
    expect(find.byKey(const Key('add-portion')), findsNothing);
  });

  testWidgets('a clip whose quote was moved to another work still says it is '
      'in the annotations', (t) async {
    final other = await library.addWork(const WorkDraft(title: 'Homo Deus'));
    await written(on: other.id);
    await show(t, portion(), row(state: 'queued'));
    expect(find.textContaining('Already in your annotations.'), findsOneWidget);
    expect(find.textContaining('Pending import'), findsNothing);
  });

  for (final bounds in [true, false]) {
    testWidgets('a quote written before the row was marked is not offered '
        'again (${bounds ? 'with' : 'without'} clip bounds)', (t) async {
      await written();
      await show(t, portion(), row(bounds: bounds));
      expect(find.byKey(const Key('add-portion')), findsNothing);
      expect(
        find.textContaining('Already in your annotations.'),
        findsOneWidget,
      );
      expect(backend.methods, contains('markQueued'));
      expect(await library.quotes(), hasLength(1));
    });

    test('adding such a clip makes no second quote '
        '(${bounds ? 'with' : 'without'} clip bounds)', () async {
      final made = await written();
      backend.bookmarkList = [row(bounds: bounds)];
      await kit.player.refreshBookmarks();
      final b = kit.player.bookmarks.single;
      final added = bounds
          ? await kit.bookmarks!.addPortion(
              b,
              const Portion(4100, 4120),
              chapters: const [],
            )
          : await kit.bookmarks!.addWhole(b);
      expect(added.alreadyThere, isTrue);
      expect(added.quote.id, made.id);
      expect(await library.quotes(), hasLength(1));
      expect(backend.methods, contains('markQueued'));
    });
  }

  testWidgets('another press\'s quote from the same stretch of the book does '
      'not stop this one being added', (t) async {
    await written(at: pressed.add(const Duration(milliseconds: 400)));
    await show(t, portion(), row());
    await t.tap(find.byKey(const Key('add-portion')));
    await t.pumpAndSettle();
    expect(await library.quotes(), hasLength(2));
  });

  testWidgets('an added bookmark\'s card offers nothing to choose', (t) async {
    await show(
      t,
      const ChecksScreen(initialTab: ChecksTab.bookmarks),
      row(state: 'queued'),
    );
    expect(find.text('Added as a quote.'), findsOneWidget);
    expect(find.text('Choose words'), findsNothing);
  });

  testWidgets('a bookmark with no audio to clip does not say it is recording '
      'one', (t) async {
    await show(
      t,
      const ChecksScreen(initialTab: ChecksTab.bookmarks),
      row(
        state: 'pending',
        bounds: false,
        words: '',
        hasClip: false,
        error: 'no_audio',
      ),
    );
    expect(
      find.text('There was no audio to make a clip from.'),
      findsOneWidget,
    );
    expect(find.textContaining('Recording its clip'), findsNothing);
  });
}
