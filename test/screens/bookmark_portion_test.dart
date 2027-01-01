import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/listen/portion/quote_audio_waiting.dart';
import 'package:tippani/screens/listen/bookmark_portion_screen.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/edge_fade_row.dart' show EdgeMask;

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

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
  late MemoryLibrary library;
  late Work work;
  late FakeAbs server;
  late ListenKit kit;
  late QuoteAudioWaiting waiting;

  Future<void> build({bool signedIn = true}) async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    library = MemoryLibrary();
    work = await library.addWork(const WorkDraft(title: 'Sapiens'));
    server = FakeAbs();
    waiting = QuoteAudioWaiting(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
    );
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
        library: library,
        workIdOf: (id) async => id == 'li-1' ? work.id : null,
        absClient: abs.client,
        waiting: waiting,
      ),
    );
    await kit.prefs.load();
    backend.calls.clear();
  }

  setUp(() async {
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

    // issue #318: at large text a time was broken over two lines and its stepper grew taller than the other
    // (the test font's glyphs are squares, far wider than the app's, so the widths here are the wider phones)
    for (final (scale, width) in [(1.5, 412.0), (2.0, 520.0)]) {
      testWidgets('a start and end time never wrap, and the two steppers are '
          'alike, at ${(scale * 100).round()}% on ${width.round()}', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await show(t, portionScreen(), [row()]);
        await t.binding.setSurfaceSize(Size(width, 2600));
        await t.pumpAndSettle();
        final sizes = <Size>[];
        for (final (label, time) in [
          ('Starts', '1:07:32'),
          ('Ends', '1:09:32'),
        ]) {
          final card = find.ancestor(
            of: find.text(label),
            matching: find.byType(Card),
          );
          sizes.add(t.getSize(card.first));
          final words = t.renderObject<RenderParagraph>(
            find.descendant(of: card.first, matching: find.text(time)),
          );
          expect(
            words.size.height,
            words.getMinIntrinsicHeight(double.infinity),
            reason: label,
          );
        }
        expect(sizes[0], sizes[1]);
      });
    }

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

    testWidgets('holding a step button goes on stepping until it is let go', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      expect(find.text('1:07:32–1:09:32'), findsOneWidget);
      final hold = await t.startGesture(
        t.getCenter(find.byTooltip('Forward 1 second').first),
      );
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      await hold.up();
      await t.pump();
      expect(find.text('1:07:32–1:09:32'), findsNothing);
      // let go means stopped: nothing moves afterwards
      final seen = (t.widgetList<Text>(find.textContaining('–')).first).data;
      await t.pump(const Duration(seconds: 2));
      expect((t.widgetList<Text>(find.textContaining('–')).first).data, seen);
    });

    testWidgets('the middle of the slider is labelled with its middle', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      // the clip runs 1:07:32 to 1:09:32, so the middle is 1:08:32; the press has its own mark
      expect(find.text('1:08:32'), findsOneWidget);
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

    testWidgets(
      'Add to annotations puts only the chosen words on the work and comes back',
      (t) async {
        await show(t, portionScreen(), [row()]);
        await t.tap(find.byKey(const Key('sentence-2')));
        await t.pump();
        await t.tap(find.byKey(const Key('sentence-4')));
        await t.pump();
        await t.tap(find.text('Add to annotations'));
        await t.pumpAndSettle();
        final q = (await library.quotes(workId: work.id)).single;
        expect(
          q.text,
          'Fiction has enabled us. We can weave common myths. Such myths give Sapiens the ability.',
        );
        expect(q.chapter, 'The Tree of Knowledge');
        expect(q.audio!.start, 4100);
        expect(find.byType(BookmarkPortionScreen), findsNothing);
        expect(find.textContaining('Added to Sapiens'), findsOneWidget);
      },
    );

    testWidgets('a clip marked added while its screen is open is not said to '
        'have lost its quote', (t) async {
      await show(t, portionScreen(), [row()]);
      backend.pushBookmarks([row(state: 'queued')]);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('add-portion')), findsNothing);
      expect(
        find.textContaining('no longer in your annotations'),
        findsNothing,
      );
    });

    testWidgets('a book that is not in the library says so and stays open', (
      t,
    ) async {
      await show(t, portionScreen(), [
        {...row(), 'itemId': 'elsewhere'},
      ]);
      await t.tap(find.text('Add to annotations'));
      await t.pumpAndSettle();
      expect(await library.quotes(), isEmpty);
      expect(find.byType(BookmarkPortionScreen), findsOneWidget);
      expect(find.textContaining('not in your library yet'), findsOneWidget);
    });

    testWidgets('a quote made from the clip opens the screen to tune it', (
      t,
    ) async {
      final q = await library.addQuote(
        QuoteDraft(
          workId: work.id,
          text: 'Fiction has enabled us.',
          audio: const QuoteAudio(start: 4100, end: 4145, itemId: 'li-1'),
        ),
      );
      await show(
        t,
        BookmarkPortionScreen(
          kit: kit,
          uuid: 'u1',
          chapters: chapters,
          quote: q,
        ),
        [row(state: 'queued')],
      );
      // it starts where the quote is, and the button changes the quote
      expect(find.text('1:08:20–1:09:05'), findsOneWidget);
      expect(find.text('Add to annotations'), findsNothing);
      await t.tap(find.byKey(const Key('sentence-3')));
      await t.pump();
      await t.tap(find.byKey(const Key('sentence-3')));
      await t.pump();
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      final all = await library.quotes(workId: work.id);
      expect(all, hasLength(1));
      expect(all.single.id, q.id);
      expect(all.single.text, 'We can weave common myths.');
      expect(all.single.audio!.start, 4116);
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
        await t.tap(find.byKey(const Key('add-portion')));
        await t.pumpAndSettle();
        expect(
          (await library.quotes(workId: work.id)).single.text,
          'whole clip words',
        );
      },
    );

    testWidgets(
      'the Filed under panel and the time steppers stand raised off the page',
      (t) async {
        await show(t, portionScreen(), [row()]);
        // a card that lies flat reads as a hole in the page (ADR-0118): both cast the card's shadow
        for (final words in [
          'Filed under An Animal of No Significance',
          'Starts',
        ]) {
          final card = find
              .ancestor(of: find.text(words), matching: find.byType(Card))
              .first;
          final sheet = t.widget<Material>(
            find.descendant(of: card, matching: find.byType(Material)).first,
          );
          expect(sheet.elevation, greaterThan(0), reason: words);
        }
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

    testWidgets('a quote already sent to Pending imports shows no Add', (
      t,
    ) async {
      // the entry an older app kept when it sent the clip to Pending imports (ADR-0057)
      await waiting.add(
        WaitingAudio.of(
          title: 'Sapiens',
          author: 'Yuval Noah Harari',
          text: 'whole clip words',
          audio: const QuoteAudio(start: 4142.4, itemId: 'li-1'),
          at: DateTime.now(),
        ),
      );
      await show(t, portionScreen(), [row(state: 'queued')]);
      expect(find.byKey(const Key('add-portion')), findsNothing);
      expect(find.textContaining('Already in Pending import'), findsOneWidget);
    });

    for (final bounds in [true, false]) {
      testWidgets('a clip added and its quote deleted since says so, not that '
          'it is in Pending import '
          '(${bounds ? 'with' : 'without'} clip bounds)', (t) async {
        // another clip of the same book still waits there: it is not this one
        await waiting.add(
          WaitingAudio.of(
            title: 'Sapiens',
            author: 'Yuval Noah Harari',
            text: 'other words',
            audio: const QuoteAudio(start: 100, itemId: 'li-1'),
            at: DateTime.now(),
          ),
        );
        await show(t, portionScreen(), [row(state: 'queued', bounds: bounds)]);
        expect(
          find.text(
            'Already added. Its quote is no longer in your annotations.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Pending import'), findsNothing);
        expect(find.byKey(const Key('add-portion')), findsNothing);
      });
    }

    testWidgets('a clip already sent cannot be moved: its handles, steppers, '
        'start-at-chapter and sentences are off', (t) async {
      await show(t, portionScreen(), [row(state: 'queued')]);
      backend.calls.clear();
      await t.tap(find.byTooltip('Forward 1 second').first);
      await t.tap(find.byKey(const Key('snap-start')));
      await t.tap(find.text('Fiction has enabled us.'));
      await t.drag(
        find.byKey(const Key('portion-handles')),
        const Offset(200, 0),
      );
      await t.pumpAndSettle();
      expect(find.text('1:07:32–1:09:32'), findsOneWidget);
      expect(backend.methods, isNot(contains('setPortion')));
      final snap = t.widget<FilledButton>(find.byKey(const Key('snap-start')));
      expect(snap.onPressed, isNull);
    });

    // #402: the phone writes `titled` once a clip's words have reached its Audiobookshelf bookmark. Only `queued`
    // says the clip has been added.
    testWidgets(
      'a synced clip the phone has titled can still be tuned and added, '
      'once',
      (t) async {
        await show(t, portionScreen(), [row(state: 'titled')]);
        expect(find.textContaining('Already in'), findsNothing);
        await t.tap(find.byTooltip('Forward 1 second').first);
        await t.pumpAndSettle();
        expect(backend.methods, contains('setPortion'));
        await t.tap(find.byKey(const Key('add-portion')));
        await t.pumpAndSettle();
        expect(backend.methods, contains('markQueued'));
        expect(await library.quotes(workId: work.id), hasLength(1));
        // the phone answers with the row added: opening it again offers no second Add
        backend.pushBookmarks([row(state: 'queued')]);
        await t.pump();
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('add-portion')), findsNothing);
        expect(
          find.textContaining('Already in your annotations'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a clip with no known place that the phone has titled can be '
        'corrected and added whole', (t) async {
      await show(t, portionScreen(), [
        row(state: 'titled', bounds: false, sentences: false),
      ]);
      expect(find.textContaining('Already in'), findsNothing);
      expect(find.byKey(const Key('edit-whole')), findsOneWidget);
      await t.tap(find.byKey(const Key('add-portion')));
      await t.pumpAndSettle();
      expect(backend.methods, contains('markQueued'));
      expect(await library.quotes(workId: work.id), hasLength(1));
    });

    testWidgets('a clip with no known place that was added shows no Add', (
      t,
    ) async {
      await show(t, portionScreen(), [
        row(state: 'queued', bounds: false, sentences: false),
      ]);
      expect(find.byKey(const Key('add-portion')), findsNothing);
      expect(find.byKey(const Key('edit-whole')), findsNothing);
    });

    testWidgets('a clip whose words could not be made says why', (t) async {
      await show(t, portionScreen(), [
        {
          ...row(state: 'clipped', sentences: false),
          'transcript': '',
          'transcribeError': 'no_speech',
        },
      ]);
      expect(find.text('No speech was heard in the clip.'), findsOneWidget);
    });

    testWidgets(
      'on a phone the upper part, cut short, fades where it goes on',
      (t) async {
        await show(t, portionScreen(), [row()]);
        await t.binding.setSurfaceSize(const Size(412, 700));
        await t.pumpAndSettle();
        expect(t.layers.whereType<ShaderMaskLayer>(), isNotEmpty);
        // and it scrolls to its end, where the chapter button is whole
        await t.dragFrom(
          t.getTopLeft(find.text('Sapiens')) + const Offset(4, 4),
          const Offset(0, -600),
        );
        await t.pumpAndSettle();

        final button = t.getRect(find.byKey(const Key('snap-start')));
        final divider = t.getRect(find.byType(Divider).first);
        expect(button.bottom, lessThanOrEqualTo(divider.top));
      },
    );

    testWidgets('Add is live while there are words', (t) async {
      await show(t, portionScreen(), [row()]);
      final b = t.widget<FilledButton>(find.byKey(const Key('add-portion')));
      expect(b.onPressed, isNotNull);
    });

    testWidgets('a line is heard with room each side, and the portion as it is '
        'chosen', (t) async {
      await show(t, portionScreen(), [row()]);
      Map<String, Object?> played() =>
          backend.calls.lastWhere((c) => c.$1 == 'playClip').$2!;

      // "We can weave common myths.", 1:08:36 to 1:08:52
      await t.tap(
        find.descendant(
          of: find.byKey(const Key('sentence-3')),
          matching: find.byTooltip('Listen to this sentence'),
        ),
      );
      await t.pump();
      expect(played()['from'], closeTo(4116 - 0.35, 1e-9));
      expect(played()['to'], closeTo(4132 + 0.3, 1e-9));
      // the second press stops it
      await t.tap(find.byKey(const Key('listen-portion')));
      await t.pump();

      await t.tap(find.byKey(const Key('listen-portion')));
      await t.pump();
      expect(played()['from'], 4052.0);
      expect(played()['to'], 4172.0);
      // sound begins a moment after the press, so Stop is still there when the
      // length has only just run out
      await t.pump(const Duration(milliseconds: 120100));
      expect(find.text('Stop'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Stop'), findsNothing);
    });
  });

  // issue #333: the tuner on a phone, and a clip with no words
  group('the portion screen on a phone', () {
    Future<void> phone(WidgetTester t, Size size) async {
      await t.binding.setSurfaceSize(null);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      // Android's status bar and gesture bar
      const bars = FakeViewPadding(top: 24, bottom: 48);
      t.view.padding = bars;
      t.view.viewPadding = bars;
      addTearDown(t.view.reset);
      await t.pumpAndSettle();
    }

    Map<String, Object?> long() => {
      ...row(),
      'sentences': [
        for (var i = 0; i < 40; i++)
          {'text': 'Sentence $i here.', 'start': i * 3, 'end': i * 3 + 3},
      ],
    };

    /// The sentences wholly on screen, between the top bar and the Add button.
    int inSight(WidgetTester t) {
      final top = t.getRect(find.byType(AppBar)).bottom;
      final foot = t.getRect(find.byKey(const Key('add-portion'))).top;
      var n = 0;
      for (var i = 0; i < 40; i++) {
        final tile = find.byKey(Key('sentence-$i'));
        if (tile.evaluate().isEmpty) continue;
        final at = t.getRect(tile);
        if (at.top >= top && at.bottom <= foot) n++;
      }
      return n;
    }

    // issue #333 and its comment. The heights are a small phone's; the test font's glyphs are squares, far wider
    // than the app's, so the large-text widths are the wider phones
    for (final (scale, width) in [(1.0, 360.0), (1.5, 412.0), (2.0, 520.0)]) {
      testWidgets('on a short phone at ${(scale * 100).round()}% nothing '
          'overflows and the sentences get the whole page', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await show(t, portionScreen(), [long()]);
        await phone(t, Size(width, 640));
        await Scrollable.ensureVisible(
          t.element(find.byKey(const Key('sentence-20'))),
        );
        await t.pumpAndSettle();
        expect(inSight(t), greaterThanOrEqualTo(scale < 2 ? 3 : 2));
      });
    }

    testWidgets('correcting a sentence with the keyboard up keeps the field on '
        'screen, with its words, and comes back to that sentence', (t) async {
      await show(t, portionScreen(), [long()]);
      await phone(t, const Size(412, 860));
      final tile = find.byKey(const Key('sentence-30'));
      await Scrollable.ensureVisible(t.element(tile), alignment: 0.5);
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: tile,
          matching: find.byTooltip('Correct the words'),
        ),
      );
      await t.pump();
      Future<void> keyboard(List<double> heights) async {
        for (final h in heights) {
          t.view.viewInsets = FakeViewPadding(bottom: h);
          t.view.padding = FakeViewPadding(top: 24, bottom: h > 0 ? 0 : 48);
          await t.pump(const Duration(milliseconds: 50));
        }
        await t.pumpAndSettle();
      }

      double top() => t.getRect(find.byType(AppBar)).bottom;
      double foot() => t.getRect(find.byKey(const Key('add-portion'))).top;
      final field = find.byKey(const Key('edit-words'));
      // the keyboard slides up
      await keyboard([100, 220, 340]);
      expect(t.testTextInput.isVisible, isTrue);
      expect(t.getRect(field).top, greaterThanOrEqualTo(top()));
      expect(t.getRect(field).bottom, lessThanOrEqualTo(foot()));
      t.testTextInput.enterText('A corrected line.');
      await t.pump();
      // and down again: the field keeps what was typed
      await keyboard([200, 0]);
      expect(find.text('A corrected line.'), findsOneWidget);
      expect(t.testTextInput.isVisible, isTrue);
      await keyboard([340]);
      expect(t.getRect(field).top, greaterThanOrEqualTo(top()));
      expect(t.getRect(field).bottom, lessThanOrEqualTo(foot()));
      await t.ensureVisible(find.byKey(const Key('save-words')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('save-words')));
      await t.pump();
      await keyboard([200, 0]);
      final set = backend.calls.where((c) => c.$1 == 'setTranscript').last;
      expect((set.$2!['texts'] as List)[30], 'A corrected line.');
      expect(t.getRect(tile).top, greaterThanOrEqualTo(top()));
      expect(t.getRect(tile).bottom, lessThanOrEqualTo(foot()));
    });

    testWidgets(
      'a run of chosen sentences is one panel, round only at its ends',
      (t) async {
        await show(t, portionScreen(const []), [row()]);
        BorderRadius shape(int i) =>
            t
                    .widget<Material>(
                      find
                          .descendant(
                            of: find.byKey(Key('sentence-$i')),
                            matching: find.byType(Material),
                          )
                          .first,
                    )
                    .borderRadius!
                as BorderRadius;
        // the whole clip is chosen: square where one sentence meets the next
        expect(shape(0).topLeft, isNot(Radius.zero));
        expect(shape(0).bottomLeft, Radius.zero);
        expect(shape(2).topLeft, Radius.zero);
        expect(shape(2).bottomRight, Radius.zero);
        expect(shape(5).bottomLeft, isNot(Radius.zero));
      },
    );

    testWidgets('the sentences fade where there are more below', (t) async {
      await show(t, portionScreen(), [long()]);
      await phone(t, const Size(412, 860));
      final mask = find.ancestor(
        of: find.byKey(const Key('sentence-0')),
        matching: find.byType(EdgeMask),
      );
      expect(mask, findsOneWidget);
      expect(t.widget<EdgeMask>(mask).after, isTrue);
    });

    for (final (what, book) in [
      ('crosses a chapter', chapters),
      ('stays in one', const <BookChapter>[]),
    ]) {
      testWidgets(
        'the Filed under card is as wide as the page when the portion '
        '$what',
        (t) async {
          await show(t, portionScreen(book), [row()]);
          await phone(t, const Size(412, 860));
          expect(
            t.getSize(find.byKey(const Key('filed-under'))).width,
            412 - 32,
          );
        },
      );
    }

    testWidgets('the chapter button stands clear of the warning above it', (
      t,
    ) async {
      await show(t, portionScreen(), [row()]);
      final words = t.getRect(find.textContaining('The start is'));
      final button = t.getRect(find.byKey(const Key('snap-start')));
      expect(button.top - words.bottom, greaterThanOrEqualTo(8));
    });

    Map<String, Object?> waiting({
      String state = 'clipped',
      bool clip = true,
      String? error,
    }) => {
      ...row(state: state, sentences: false, bounds: clip),
      'transcript': '',
      'hasClip': clip,
      'transcribeError': ?error,
    };

    bool addIsOn(WidgetTester t) =>
        t
            .widget<FilledButton>(find.byKey(const Key('add-portion')))
            .onPressed !=
        null;

    testWidgets(
      'a clip still being recorded says so, offers to type the words, '
      'and has nothing to add',
      (t) async {
        // as the phone holds it: no clip yet, so no times either
        await show(t, portionScreen(), [
          waiting(state: 'pending', clip: false),
        ]);
        expect(
          find.text('No words yet. The clip is still being recorded.'),
          findsOneWidget,
        );
        expect(find.textContaining('No audiobook bookmarks'), findsNothing);
        expect(find.text('Type them yourself'), findsOneWidget);
        expect(find.byTooltip('Correct the words'), findsNothing);
        expect(addIsOn(t), isFalse);
      },
    );

    // a small phone, with the wider phones for large text (the test font's glyphs are squares)
    for (final (scale, width) in [(1.0, 360.0), (1.5, 412.0), (2.0, 520.0)]) {
      testWidgets(
        'on a short phone at ${(scale * 100).round()}% why Add is off '
        'is in the first view, once',
        (t) async {
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await show(t, portionScreen(), [waiting(error: 'no_speech')]);
          await phone(t, Size(width, 640));
          final why = find.text('No words yet.');
          expect(why, findsOneWidget);
          expect(why.hitTestable(), findsOneWidget);
          expect(
            t.getRect(why).bottom,
            lessThanOrEqualTo(
              t.getRect(find.byKey(const Key('add-portion'))).top,
            ),
          );

          // while typing, the keyboard takes the room and nothing overflows
          await t.ensureVisible(find.byKey(const Key('type-words')));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('type-words')));
          await t.pump();
          t.view.viewInsets = const FakeViewPadding(bottom: 300);
          t.view.padding = const FakeViewPadding(top: 24);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(why, findsOneWidget);
        },
      );
    }

    testWidgets('a clip whose words failed offers to type them, and Add comes '
        'on once there are some', (t) async {
      await show(t, portionScreen(), [waiting(error: 'no_speech')]);
      expect(find.text('No words yet.'), findsOneWidget);
      expect(find.text('No speech was heard in the clip.'), findsOneWidget);
      expect(find.text('Words for the whole clip (no times)'), findsNothing);
      expect(find.byTooltip('Correct the words'), findsNothing);
      expect(find.text('Listen'), findsOneWidget);
      expect(addIsOn(t), isFalse);

      // ticking an empty box writes nothing: the phone may still make the words
      await t.tap(find.text('Type them yourself'));
      await t.pump();
      await t.tap(find.byKey(const Key('save-words')));
      await t.pump();
      expect(backend.methods, isNot(contains('setTranscript')));

      await t.tap(find.text('Type them yourself'));
      await t.pump();
      await t.enterText(find.byKey(const Key('edit-words')), 'My own words.');
      await t.tap(find.byKey(const Key('save-words')));
      await t.pump();
      expect(
        backend.calls
            .where((c) => c.$1 == 'setTranscript')
            .single
            .$2!['transcript'],
        'My own words.',
      );
      // the phone answers with the row as it now is
      backend.pushBookmarks([
        {...waiting(error: 'no_speech'), 'transcript': 'My own words.'},
      ]);
      await t.pump();
      await t.pump();
      expect(find.text('My own words.'), findsOneWidget);
      expect(addIsOn(t), isTrue);
      await t.tap(find.byKey(const Key('add-portion')));
      await t.pumpAndSettle();
      expect(
        (await library.quotes(workId: work.id)).single.text,
        'My own words.',
      );
    });
  });

  group('the bookmarks list', () {
    testWidgets('a clip whose words were typed by hand reads as ready', (
      t,
    ) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [
        {...row(state: 'clipped', sentences: false), 'transcript': 'typed'},
      ]);
      expect(find.text('Words ready to add to annotations.'), findsOneWidget);
    });

    testWidgets(
      'a clip that knows its place has a button to choose its words, which opens the portion screen',
      (t) async {
        await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [
          row(),
        ]);
        final press = find.widgetWithText(FilledButton, 'Choose words');
        expect(press, findsOneWidget);
        await t.tap(press);
        await t.pumpAndSettle();
        expect(find.byType(BookmarkPortionScreen), findsOneWidget);
      },
    );

    testWidgets('an old row has no portion line and opens to be added whole', (
      t,
    ) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [
        row(bounds: false),
      ]);
      expect(find.text('Choose words'), findsNothing);
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add to annotations'));
      await t.pumpAndSettle();
      expect(
        (await library.quotes(workId: work.id)).single.text,
        'whole clip words',
      );
    });

    testWidgets('a chosen portion is shown on its card', (t) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [
        {...row(), 'portionStart': 4100.0, 'portionEnd': 4145.0},
      ]);
      expect(find.text('Portion 1:08:20–1:09:05'), findsOneWidget);
    });
  });

  group('a clip with no words, from the Bookmarks tab (#382)', () {
    Map<String, Object?> wordless({
      String state = 'clipped',
      bool bounds = true,
      String? error,
    }) => {
      ...row(state: state, sentences: false, bounds: bounds),
      'transcript': null,
      'hasClip': bounds,
      'transcribeError': ?error,
    };

    /// The row as the phone sends it back once it has the words of the last setTranscript.
    Map<String, Object?> kept(Map<String, Object?> was) => {
      ...was,
      'transcript': backend.calls
          .lastWhere((c) => c.$1 == 'setTranscript')
          .$2!['transcript'],
      'transcribeError': null,
    };

    Future<void> openRow(WidgetTester t, Map<String, Object?> r) async {
      await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [r]);
      // the card itself, not a button on it
      await t.tap(find.text('Sapiens'));
      await t.pumpAndSettle();
    }

    Future<void> type(WidgetTester t, String words) async {
      await t.enterText(find.byKey(const Key('edit-words')), words);
      await t.tap(find.byKey(const Key('save-words')));
      await t.pump();
    }

    for (final (what, r) in [
      ('still being recorded', wordless(state: 'pending', bounds: false)),
      (
        'with no audio to make a clip from',
        wordless(state: 'pending', bounds: false, error: 'no_audio'),
      ),
      ('whose words failed', wordless(error: 'no_speech')),
    ]) {
      testWidgets('a clip $what opens, takes words and shows them', (t) async {
        await openRow(t, r);
        await t.tap(find.text('Type them yourself'));
        await t.pump();
        await type(t, 'My own words.');
        backend.pushBookmarks([kept(r)]);
        await t.pumpAndSettle();
        expect(find.text('My own words.'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.byType(BookmarkPortionScreen), findsNothing);
        expect(find.text('My own words.'), findsOneWidget);
        expect(find.text('Words ready to add to annotations.'), findsOneWidget);
      });
    }

    for (final bounds in [true, false]) {
      testWidgets('the card of a clip with no words has a button to type them, '
          'not to choose them (${bounds ? 'with' : 'without'} times)', (
        t,
      ) async {
        await show(t, const ChecksScreen(initialTab: ChecksTab.bookmarks), [
          wordless(bounds: bounds),
        ]);
        expect(find.text('Choose words'), findsNothing);
        await t.tap(find.widgetWithText(FilledButton, 'Type them yourself'));
        await t.pumpAndSettle();
        expect(find.byType(BookmarkPortionScreen), findsOneWidget);
      });
    }

    testWidgets('words typed into a clip with no audio can be corrected, and '
        'cleared again', (t) async {
      final r = {
        ...wordless(state: 'pending', bounds: false),
        'transcript': 'Typed wrnog.',
      };
      await openRow(t, r);
      await t.tap(find.byKey(const Key('edit-whole')));
      await t.pump();
      await type(t, 'Typed wrong.');
      expect(backend.calls.last.$2!['transcript'], 'Typed wrong.');
      backend.pushBookmarks([kept(r)]);
      await t.pump();
      await t.pump();
      await t.tap(find.byKey(const Key('edit-whole')));
      await t.pump();
      await type(t, '');
      expect(backend.calls.last.$2!['transcript'], '');
    });

    for (final bounds in [true, false]) {
      testWidgets(
        'words the phone makes while the reader types do not take the '
        'box away (${bounds ? 'a clip with' : 'a clip without'} times)',
        (t) async {
          final r = wordless(bounds: bounds);
          await openRow(t, r);
          await t.tap(find.text('Type them yourself'));
          await t.pump();
          await t.enterText(find.byKey(const Key('edit-words')), 'Half typ');
          backend.pushBookmarks([
            {
              ...r,
              'state': 'transcribed',
              'transcript': 'Heard by the phone.',
              'sentences': [
                {'text': 'Heard by the phone.', 'start': 31, 'end': 42},
              ],
            },
          ]);
          await t.pump();
          await t.pump();
          expect(find.text('Half typ'), findsOneWidget);
          expect(find.text('No words yet.'), findsNothing);
          // the phone's words are not added from under the box
          expect(
            t
                .widget<FilledButton>(find.byKey(const Key('add-portion')))
                .onPressed,
            isNull,
          );
          await type(t, 'Half typed, now whole.');
          expect(
            backend.calls.last.$2!['transcript'],
            'Half typed, now whole.',
          );
        },
      );

      testWidgets('an empty box ticked after the phone made words leaves them '
          '(${bounds ? 'a clip with' : 'a clip without'} times)', (t) async {
        final r = wordless(bounds: bounds);
        await openRow(t, r);
        await t.tap(find.text('Type them yourself'));
        await t.pump();
        backend.pushBookmarks([
          {...r, 'state': 'transcribed', 'transcript': 'Heard by the phone.'},
        ]);
        await t.pump();
        await t.pump();
        await t.tap(find.byKey(const Key('save-words')));
        await t.pump();
        expect(backend.methods, isNot(contains('setTranscript')));
        expect(find.text('Heard by the phone.'), findsOneWidget);
      });
    }
  });

  group('adding a portion', () {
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
      final r = await kit.bookmarks!.addPortion(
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
      await kit.bookmarks!.addPortion(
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
      final r = await kit.bookmarks!.addPortion(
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
      final r = await kit.bookmarks!.addPortion(
        clip(row(synced: false)),
        const Portion(4100, 4145),
        chapters: chapters,
      );
      expect(r.bookmark, BookmarkMove.notSent);
      expect(server.bookmarks, isEmpty);
      // the quote still went
      expect(await library.quotes(workId: work.id), hasLength(1));
    });

    testWidgets(
      'no Audiobookshelf sign-in: the quote goes, the bookmark stays',
      (t) async {
        await build(signedIn: false);
        await seed(t);
        final r = await kit.bookmarks!.addPortion(
          clip(),
          const Portion(4100, 4145),
          chapters: chapters,
        );
        expect(r.bookmark, BookmarkMove.noClient);
        expect(await library.quotes(workId: work.id), hasLength(1));
        final set = backend.calls.where((c) => c.$1 == 'setPortion').single;
        expect(set.$2!.containsKey('moved'), isFalse);
      },
    );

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
