import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/player/play_from_here.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

/// "Play from here" on a quote that holds where in the audiobook it was said (ADR-0057).
const audio = QuoteAudio(start: 4100.5, end: 4145, itemId: 'li-1');

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

void main() {
  late FakeListenBackend backend;
  late FakeAbs server;
  late ListenKit kit;

  Future<void> build({bool signedIn = true}) async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    server = FakeAbs();
    final abs = AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: server.client,
    );
    if (signedIn) {
      await abs.signInWithPassword('https://abs.example', 'test', '1234');
    }
    final player = ListenController(backend);
    kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
    );
    backend.calls.clear();
  }

  setUp(build);

  Map<String, Object?>? played() {
    final c = backend.calls.where((c) => c.$1 == 'play');
    return c.isEmpty ? null : c.single.$2;
  }

  Future<void> keepOnPhone() async {
    backend.downloadList = [
      {'itemId': 'li-1', 'state': 'done'},
    ];
    await kit.player.refreshDownloads();
  }

  group('playFromHere', () {
    test('starts the book at the quote\'s start, with the book\'s own title and cover', () async {
      final r = await playFromHere(kit, audio, title: 'x', author: 'y');
      expect(r, PlayFromHereResult.started);
      final p = played()!;
      expect(p['itemId'], 'li-1');
      expect(p['startSeconds'], 4100.5);
      expect(p['title'], 'Sapiens');
      expect(p['author'], 'Yuval Noah Harari');
      expect(p['coverUrl'], isNotNull);
    });

    test(
      'not signed in to Audiobookshelf: nothing starts and it says why',
      () async {
        await build(signedIn: false);
        final r = await playFromHere(kit, audio, title: 'x', author: 'y');
        expect(r, PlayFromHereResult.notConnected);
        expect(played(), isNull);
      },
    );

    test('a book Audiobookshelf no longer has does not start', () async {
      server.bookGone = true;
      final r = await playFromHere(kit, audio, title: 'x', author: 'y');
      expect(r, PlayFromHereResult.gone);
      expect(played(), isNull);
    });

    test('no network and the book not on the phone does not start', () async {
      server.unreachable = true;
      final r = await playFromHere(kit, audio, title: 'x', author: 'y');
      expect(r, PlayFromHereResult.unreachable);
      expect(played(), isNull);
    });

    test('a book kept on the phone plays with no network and no sign-in, from the quote\'s time', () async {
      await keepOnPhone();
      server.unreachable = true;
      expect(
        await playFromHere(kit, audio, title: 'Sapiens', author: 'Harari'),
        PlayFromHereResult.started,
      );
      expect(played()!['startSeconds'], 4100.5);
      expect(played()!['title'], 'Sapiens');

      backend.calls.clear();
      await build(signedIn: false);
      await keepOnPhone();
      expect(
        await playFromHere(kit, audio, title: 'Sapiens', author: 'Harari'),
        PlayFromHereResult.started,
      );
    });

    test('a download that has not finished is not a copy to play', () async {
      backend.downloadList = [
        {'itemId': 'li-1', 'state': 'downloading'},
      ];
      await kit.player.refreshDownloads();
      server.unreachable = true;
      expect(
        await playFromHere(kit, audio, title: 'x', author: 'y'),
        PlayFromHereResult.unreachable,
      );
    });

    test('only a quote with a start and a book offers it', () {
      expect(canPlayFromHere(null), isFalse);
      expect(canPlayFromHere(const QuoteAudio(start: 5)), isFalse);
      expect(canPlayFromHere(audio), isTrue);
    });
  });

  group('the quote page', () {
    Future<void> open(
      WidgetTester t, {
      QuoteAudio? withAudio,
      bool withKit = true,
    }) async {
      t.view.physicalSize = const Size(800, 2000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Sapiens'));
      final q = await lib.addQuote(
        QuoteDraft(
          text: 'Fiction has enabled us.',
          workId: w.id,
          audio: withAudio,
        ),
      );
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: ListenScope(
            kit: withKit ? kit : null,
            editions: null,
            child: MaterialApp(
              home: QuoteScreen(store: lib, quoteId: q.id, picker: _Picker()),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      addTearDown(() => t.pumpWidget(const SizedBox()));
    }

    testWidgets('a quote with no audio time has no Play from here', (t) async {
      await open(t);
      expect(find.text('Play from here'), findsNothing);
    });

    testWidgets('a quote with one starts the book at that time', (t) async {
      await open(t, withAudio: audio);
      await t.tap(find.text('Play from here'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(played()!['startSeconds'], 4100.5);
      expect(played()!['itemId'], 'li-1');
    });

    testWidgets('with no sign-in it says so in words and starts nothing', (
      t,
    ) async {
      await build(signedIn: false);
      await open(t, withAudio: audio);
      await t.tap(find.text('Play from here'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('not connected on this phone'),
        findsOneWidget,
      );
      expect(played(), isNull);
    });

    testWidgets('with no listening part at all it says the same', (t) async {
      await open(t, withAudio: audio, withKit: false);
      await t.tap(find.text('Play from here'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('not connected on this phone'),
        findsOneWidget,
      );
    });

    testWidgets('a book that is gone says so', (t) async {
      server.bookGone = true;
      await open(t, withAudio: audio);
      await t.tap(find.text('Play from here'));
      await t.pumpAndSettle();
      expect(find.textContaining('no longer has this book'), findsOneWidget);
      expect(played(), isNull);
    });
  });
}
