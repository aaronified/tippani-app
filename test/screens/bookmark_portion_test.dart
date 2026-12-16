import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/screens/listen/bookmark_portion_screen.dart';
import 'package:tippani/screens/listen/bookmarks_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_checks.dart';
import '../support/fake_listen.dart';

/// The mockup's book: Chapter 2 begins at 1:08:14 (4094 s), the clip runs 1:07:32 to 1:09:32 and was pressed at 1:09:02.
final chapters = bookChapters([
  (title: 'An Animal of No Significance', start: 0, end: 4094),
  (title: 'The Tree of Knowledge', start: 4094, end: 9000),
]);

Map<String, Object?> row({
  String uuid = 'u1',
  String state = 'transcribed',
  bool sentences = true,
  bool synced = true,
  bool bounds = true,
}) => {
  'uuid': uuid,
  'itemId': 'li-1',
  'bookTitle': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'language': 'English',
  'positionSeconds': 4142.4,
  'chapterTitle': 'Chapter 2',
  'createdAt': DateTime.utc(2026, 11, 28, 14, 5).millisecondsSinceEpoch,
  'state': state,
  'transcript': 'whole clip words',
  'hasClip': true,
  'absSynced': synced,
  if (bounds) 'clipStartSeconds': 4052.0,
  if (bounds) 'clipSeconds': 120.0,
  if (sentences)
    'sentences': [
      {'text': 'That is the end of the first chapter.', 'start': 31, 'end': 42},
      {'text': 'Chapter two. The Tree of Knowledge.', 'start': 42, 'end': 48},
      {'text': 'Fiction has enabled us.', 'start': 48, 'end': 64},
      {'text': 'We can weave common myths.', 'start': 64, 'end': 80},
      {'text': 'Such myths give Sapiens the ability.', 'start': 80, 'end': 93},
      {
        'text': 'Ants and bees can also work together.',
        'start': 93,
        'end': 120,
      },
    ],
};

void main() {
  late FakeListenBackend backend;
  late FakeImports imports;
  late FakeAbs server;
  late ListenKit kit;
  Capabilities? caps;

  Future<void> build({bool signedIn = true}) async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    imports = FakeImports();
    server = FakeAbs();
    final abs = (await connectedAbs(
      server,
      account: 'phone',
      connected: signedIn,
    )).account;
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(
        player: player,
        imports: imports,
        absClient: abs.client,
        capabilities: () => caps,
      ),
    );
    await kit.prefs.load();
    backend.calls.clear();
  }

  setUp(() async {
    caps = null;
    await build();
  });

  Future<void> show(WidgetTester t, Widget screen, List<Object?> rows) async {
    await t.binding.setSurfaceSize(const Size(800, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) {
                  return Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(
                        c,
                      ).push(MaterialPageRoute<void>(builder: (_) => screen)),
                      child: const Text('open'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    backend.pushBookmarks(rows);
    await t.pump();
    await t.pump();
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Widget portionScreen([List<BookChapter>? c]) =>
      BookmarkPortionScreen(kit: kit, uuid: 'u1', chapters: c ?? chapters);

  group('the portion screen', () {
    testWidgets('opens on the whole clip with the crossing warning', (t) async {
      await show(t, portionScreen(), [row()]);
      expect(
        find.text('Filed under An Animal of No Significance'),
        findsOneWidget,
      );
      expect(find.text('1:07:32–1:09:32'), findsOneWidget);
      expect(
        find.textContaining(
          'The start is 42 s before The Tree of Knowledge begins (1:08:14)',
        ),
        findsOneWidget,
      );
      expect(find.text('Ends in The Tree of Knowledge'), findsOneWidget);
      expect(find.byKey(const Key('snap-start')), findsOneWidget);
    });

    testWidgets(
      'moving a handle brings the words at that time into view, and the words can be heard and corrected in place',
      (t) async {
        final many = {
          ...row(),
          'sentences': [
            for (var i = 0; i < 40; i++)
              {
                'text': 'Sentence number $i said at some length here.',
                'start': i * 3,
                'end': i * 3 + 3,
              },
          ],
        };
        await show(t, portionScreen(), [many]);
        await t.binding.setSurfaceSize(const Size(400, 800));
        await t.pumpAndSettle();
        // at first the list is at its top: the last words are well below the screen
        expect(
          t.getRect(find.byKey(const Key('sentence-36'))).top,
          greaterThan(800),
        );
        // dragging the start handle most of the way along the clip
        final track = t.getRect(find.byKey(const Key('portion-handles')));
        final start = Offset(track.left + 24, track.center.dy);
        await t.dragFrom(start, Offset(track.width * 0.8, 0));
        await t.pumpAndSettle();
        final seen = t.getRect(find.byKey(const Key('sentence-36')));
        expect(seen.top, lessThan(800));
        expect(seen.bottom, greaterThan(0));

        // listen to the portion, then stop
        await t.tap(find.byKey(const Key('listen-portion')));
        await t.pump();
        expect(backend.methods, contains('playClip'));
        expect(find.text('Stop'), findsOneWidget);
        await t.tap(find.byKey(const Key('listen-portion')));
        await t.pump();
        expect(backend.methods, contains('stopClip'));

        // correct one sentence where it stands
        await t.ensureVisible(find.byTooltip('Correct the words').first);
        await t.tap(find.byTooltip('Correct the words').first);
        await t.pump();
        await t.enterText(
          find.byKey(const Key('edit-words')),
          'A corrected line.',
        );
        await t.tap(find.byKey(const Key('save-words')));
        await t.pump();
        final set = backend.calls.where((c) => c.$1 == 'setTranscript').last;
        expect(
          (set.$2!['texts'] as List).contains('A corrected line.'),
          isTrue,
        );
        expect((set.$2!['texts'] as List), hasLength(40));
      },
    );

    testWidgets('a sentence says who speaks it: the voice, or the name the '
        'reader gave it; a clip with no voices says nothing', (t) async {
      final voiced = {
        ...row(),
        'sentences': [
          {'text': 'Call me Ishmael.', 'start': 31, 'end': 42, 'speaker': 'S1'},
          {'text': 'So was I.', 'start': 42, 'end': 48, 'speaker': 'S2'},
          {'text': 'Nobody knows who.', 'start': 48, 'end': 64},
        ],
        'speakerNames': {'S2': 'Queequeg'},
      };
      await show(t, portionScreen(), [voiced]);
      Finder inTile(int i, Pattern p) => find.descendant(
        of: find.byKey(Key('sentence-$i')),
        matching: find.textContaining(p),
      );
      expect(inTile(0, '· S1'), findsOneWidget);
      expect(inTile(1, '· Queequeg'), findsOneWidget);
      expect(inTile(2, '·'), findsNothing);
      // and the name is kept through the player
      await kit.player.setSpeakerName('u1', 'S1', 'Ishmael');
      final set = backend.calls.where((c) => c.$1 == 'setSpeakerName').single;
      expect(set.$2, {'uuid': 'u1', 'speaker': 'S1', 'name': 'Ishmael'});
    });

    testWidgets('one tap moves the start to the chapter line', (t) async {
      await show(t, portionScreen(), [row()]);
      await t.ensureVisible(find.byKey(const Key('snap-start')));
      await t.tap(find.byKey(const Key('snap-start')));
      await t.pumpAndSettle();
      expect(find.text('Filed under The Tree of Knowledge'), findsOneWidget);
      expect(find.text('1:08:14–1:09:32'), findsOneWidget);
      expect(find.byKey(const Key('snap-start')), findsNothing);
      expect(find.textContaining('The start is'), findsNothing);
      final set = backend.calls.where((c) => c.$1 == 'setPortion').last;
      expect(set.$2!['start'], 4094.0);
      expect(set.$2!['end'], 4172.0);
    });

    testWidgets('the one-second buttons move a handle and the card follows', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      await t.tap(find.byTooltip('Forward 1 second').first);
      await t.pump();
      expect(find.text('1:07:33–1:09:32'), findsOneWidget);
      await t.tap(find.byTooltip('Back 1 second').last);
      await t.pump();
      expect(find.text('1:07:33–1:09:31'), findsOneWidget);
    });

    testWidgets('tapping two sentences chooses the portion between them', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      expect(
        find.text('Chapter two. The Tree of Knowledge. starts'),
        findsNothing,
      );
      // the line where Chapter 2 begins sits between the two sentences it separates
      expect(
        find.text('The Tree of Knowledge starts · 1:08:14'),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('sentence-2')));
      await t.pump();
      await t.tap(find.byKey(const Key('sentence-4')));
      await t.pump();
      expect(find.text('1:08:20–1:09:05'), findsOneWidget);
      expect(find.text('Filed under The Tree of Knowledge'), findsOneWidget);
      expect(find.text('6 s into the chapter · 45 s'), findsOneWidget);
      expect(find.byKey(const Key('snap-start')), findsNothing);
    });

    testWidgets('sending queues only the chosen words with the portion time', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      await t.tap(find.byKey(const Key('sentence-2')));
      await t.pump();
      await t.tap(find.byKey(const Key('sentence-4')));
      await t.pump();
      await t.tap(find.byKey(const Key('send-portion')));
      await t.pumpAndSettle();
      expect(imports.queuedOnce.single.$1, 'bookmark-u1.md');
      final md = imports.queuedOnce.single.$2;
      expect(md, contains('## The Tree of Knowledge'));
      expect(md, contains('1:08:20–1:09:05 · The Tree of Knowledge'));
      expect(
        md,
        contains('Fiction has enabled us. We can weave common myths.'),
      );
      expect(md, isNot(contains('Ants and bees')));
      expect(md, isNot(contains('end of the first chapter')));
      expect(find.byType(BookmarkPortionScreen), findsNothing);
    });

    testWidgets(
      'a phone speech clip has no sentences: words are the whole clip',
      (t) async {
        await show(t, portionScreen(), [row(sentences: false)]);
        expect(
          find.text('Words for the whole clip (no times)'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('sentence-0')), findsNothing);
        expect(find.text('whole clip words'), findsOneWidget);
        await t.tap(find.byKey(const Key('send-portion')));
        await t.pumpAndSettle();
        expect(imports.queuedOnce.single.$2, contains('whole clip words'));
      },
    );

    testWidgets('a book with no chapters shows the time and no warning', (
      t,
    ) async {
      await show(t, portionScreen(const []), [row()]);
      expect(find.text('Where in the book'), findsOneWidget);
      expect(find.byKey(const Key('snap-start')), findsNothing);
      expect(find.textContaining('Filed under'), findsNothing);
    });

    testWidgets('a quote already sent shows no Send', (t) async {
      await show(t, portionScreen(), [row(state: 'queued')]);
      expect(find.byKey(const Key('send-portion')), findsNothing);
      expect(find.textContaining('Already in Pending imports'), findsOneWidget);
    });

    testWidgets('Send is never greyed', (t) async {
      await show(t, portionScreen(), [row()]);
      final b = t.widget<FilledButton>(find.byKey(const Key('send-portion')));
      expect(b.onPressed, isNotNull);
    });
  });

  group('the bookmarks list', () {
    testWidgets('a clip that knows its place opens the portion screen', (
      t,
    ) async {
      await show(t, BookmarksScreen(kit: kit), [row()]);
      expect(find.text('Choose the portion, then send it'), findsOneWidget);
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      expect(find.byType(BookmarkPortionScreen), findsOneWidget);
    });

    testWidgets('an old row has no portion line and is not a link', (t) async {
      await show(t, BookmarksScreen(kit: kit), [row(bounds: false)]);
      expect(find.text('Choose the portion, then send it'), findsNothing);
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      expect(find.byType(BookmarkPortionScreen), findsNothing);
    });

    testWidgets('a chosen portion is shown on its card', (t) async {
      await show(t, BookmarksScreen(kit: kit), [
        {...row(), 'portionStart': 4100.0, 'portionEnd': 4145.0},
      ]);
      expect(find.text('Portion 1:08:20–1:09:05'), findsOneWidget);
    });
  });

  group('sending a portion', () {
    BookmarkClip clip([Map<String, Object?>? r]) =>
        BookmarkClip.fromMap(r ?? row())!;

    Future<void> seed(WidgetTester t, [List<Object?>? rows]) async {
      await show(t, const SizedBox(), rows ?? [row()]);
    }

    testWidgets('the Audiobookshelf bookmark moves to the portion start', (
      t,
    ) async {
      await seed(t);
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      final r = await kit.bookmarks!.sendPortion(
        clip(),
        const Portion(4100, 4145),
        chapters: chapters,
      );
      expect(r.bookmark, BookmarkMove.moved);
      expect(server.bookmarks.containsKey(4100), isTrue);
      expect(server.bookmarks.containsKey(4142), isFalse);
      final set = backend.calls.where((c) => c.$1 == 'setPortion').single;
      expect(set.$2, {
        'uuid': 'u1',
        'start': 4100.0,
        'end': 4145.0,
        'moved': true,
      });
    });

    testWidgets('the new bookmark is titled with the chosen words', (t) async {
      await seed(t);
      await kit.bookmarks!.sendPortion(
        clip(),
        const Portion(4100, 4145),
        chapters: chapters,
      );
      expect(
        server.bookmarks[4100]!['title'],
        'Fiction has enabled us. We can weave common myths. Such…',
      );
    });

    testWidgets('a portion in the same second as the press moves nothing', (
      t,
    ) async {
      await seed(t);
      server.bookmarks[4142] = {'time': 4142, 'title': 'old'};
      final r = await kit.bookmarks!.sendPortion(
        clip(),
        const Portion(4142.9, 4160),
        chapters: chapters,
      );
      expect(r.bookmark, BookmarkMove.unchanged);
      expect(server.bookmarks.keys, [4142]);
    });

    testWidgets('a press not yet on the server is left to the queue', (
      t,
    ) async {
      await seed(t);
      final r = await kit.bookmarks!.sendPortion(
        clip(row(synced: false)),
        const Portion(4100, 4145),
        chapters: chapters,
      );
      expect(r.bookmark, BookmarkMove.notSent);
      expect(server.bookmarks, isEmpty);
      // the quote still went
      expect(imports.queuedOnce, hasLength(1));
    });

    testWidgets(
      'no Audiobookshelf sign-in: the quote goes, the bookmark stays',
      (t) async {
        await build(signedIn: false);
        await seed(t);
        final r = await kit.bookmarks!.sendPortion(
          clip(),
          const Portion(4100, 4145),
          chapters: chapters,
        );
        expect(r.bookmark, BookmarkMove.noClient);
        expect(imports.queuedOnce, hasLength(1));
        final set = backend.calls.where((c) => c.$1 == 'setPortion').single;
        expect(set.$2!.containsKey('moved'), isFalse);
      },
    );

    testWidgets('old server: text only, no audio fields', (t) async {
      await seed(t);
      final r = await kit.bookmarks!.sendPortion(
        clip(),
        const Portion(4100, 4145),
        chapters: chapters,
      );
      expect(r.audio, isNull);
      final md = imports.queuedOnce.single.$2;
      expect(md, contains('## The Tree of Knowledge'));
      expect(
        md,
        contains('- location: 1:08:20–1:09:05 · The Tree of Knowledge'),
      );
    });

    testWidgets('new server: the audio fields come with the start chapter', (
      t,
    ) async {
      caps = const Capabilities(
        version: '3.15',
        apiRevision: 9,
        minClientRevision: 1,
        features: {'quote-audio-time'},
      );
      await seed(t);
      final r = await kit.bookmarks!.sendPortion(
        clip(),
        const Portion(4060, 4140),
        chapters: chapters,
      );
      expect(r.audio!.toJson(), {
        'start': 4060.0,
        'end': 4140.0,
        'item_id': 'li-1',
        'chapter': {'index': 0, 'title': 'An Animal of No Significance'},
        'end_chapter': {'index': 1, 'title': 'The Tree of Knowledge'},
      });
    });

    testWidgets(
      'a quote that crosses a chapter names the end chapter in words',
      (t) async {
        await seed(t);
        await kit.bookmarks!.sendPortion(
          clip(),
          const Portion(4060, 4140),
          chapters: chapters,
        );
        final md = imports.queuedOnce.single.$2;
        expect(md, contains('## An Animal of No Significance'));
        expect(md, contains('ends in The Tree of Knowledge'));
      },
    );

    testWidgets('a clip that knows its place is no longer queued on its own', (
      t,
    ) async {
      await seed(t, [row(), row(uuid: 'old', bounds: false, sentences: false)]);
      final n = await kit.bookmarks!.sendTranscribed();
      // only the old row, which cannot choose a portion, goes the old way
      expect(n, 1);
      expect(imports.queuedOnce.single.$1, 'bookmark-old.md');
    });

    test('a title is cut at a word', () {
      expect(BookmarkPipeline.bookmarkTitle('Short words'), 'Short words');
      final t = BookmarkPipeline.bookmarkTitle(
        'Cognitive scientists believe this was the dawn of something new and plants and animals had been shaped',
      );
      expect(t.endsWith('…'), isTrue);
      expect(t.length, lessThanOrEqualTo(61));
    });
  });
}
