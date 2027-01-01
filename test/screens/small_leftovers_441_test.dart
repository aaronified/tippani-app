import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/bookmark_pipeline.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/screens/listen/bookmark_portion_screen.dart';
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/quote_context.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/memory_library.dart';

// Small leftovers (issues #436, #439 and #441).

/// A paired phone whose next send of settings waits for [release], so something can happen while it is out.
Future<({FakeServer server, PairedPreferences prefs})> _paired() async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  final settings = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = AppController(settings, clientFactory: server.factory);
  await controller.load();
  await controller.pair('ABCD2345', 'My phone');
  return (server: server, prefs: PairedPreferences(controller, settings));
}

/// Runs [meanwhile] while the queued settings are on their way to the server.
Future<void> _duringSend(
  FakeServer server,
  PairedPreferences prefs,
  Future<void> Function() meanwhile,
) async {
  final out = Completer<void>(), release = Completer<void>();
  server.extra = (req, path) async {
    if (req.method == 'PUT' &&
        path == '/auth/me/preferences' &&
        !out.isCompleted) {
      out.complete();
      await release.future;
    }
    return null;
  };
  final run = prefs.flush();
  await out.future;
  await meanwhile();
  release.complete();
  await run;
}

class _Lines implements QuoteContextSource {
  @override
  Future<QuoteContext?> fetch(
    Quote quote,
    Work? work, {
    int? before,
    int? after,
  }) async => QuoteContext(
    before: '',
    body: quote.text,
    after: '',
    unit: 'paragraph',
    shownBefore: 0,
    shownAfter: 0,
    storedBefore: 0,
    storedAfter: 0,
    boundBefore: false,
    boundAfter: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a setting changed while the waiting ones are being sent', () {
    test('another setting is still sent afterwards', () async {
      final r = await _paired();
      r.server.unreachable = true;
      await r.prefs.save({'srDaily': 12});
      r.server.unreachable = false;
      await _duringSend(r.server, r.prefs, () async {
        r.server.unreachable = true;
        await r.prefs.save({'srSubmit': true});
        r.server.unreachable = false;
      });
      expect(r.prefs.hasPending, isTrue);
      await r.prefs.refresh();
      expect(r.server.prefs['srSubmit'], isTrue);
      expect(r.prefs.prefs.srSubmit, isTrue);
      expect(r.prefs.hasPending, isFalse);
    });

    test('the same setting goes up with its newer value', () async {
      final r = await _paired();
      r.server.unreachable = true;
      await r.prefs.save({'srDaily': 12});
      r.server.unreachable = false;
      await _duringSend(r.server, r.prefs, () async {
        r.server.unreachable = true;
        await r.prefs.save({'srDaily': 10});
        r.server.unreachable = false;
      });
      expect(r.prefs.prefs.srDaily, 10);
      await r.prefs.refresh();
      expect(r.server.prefs['srDaily'], 10);
      expect(r.prefs.prefs.srDaily, 10);
    });
  });

  testWidgets('the whole-portion Listen gives a portion of one line the room '
      'the line gets', (t) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeListenBackend();
    final library = MemoryLibrary();
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(backend);
    final kit = ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      bookmarks: BookmarkPipeline(
        player: player,
        library: library,
        workIdOf: (_) async => null,
      ),
    );
    await t.binding.setSurfaceSize(const Size(800, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          child: MaterialApp(
            home: BookmarkPortionScreen(kit: kit, uuid: 'u1', chapters: []),
          ),
        ),
      ),
    );
    backend.pushBookmarks([
      {
        'uuid': 'u1',
        'itemId': 'li-1',
        'bookTitle': 'Sapiens',
        'positionSeconds': 4100.0,
        'createdAt': 0,
        'state': 'transcribed',
        'transcript': 'Not to. Accept it.',
        'hasClip': true,
        'clipStartSeconds': 4052.0,
        'clipSeconds': 120.0,
        // the portion is the second line alone
        'portionStart': 4072.0,
        'portionEnd': 4080.0,
        'sentences': [
          {'text': 'Not to.', 'start': 10, 'end': 20},
          {'text': 'Accept it.', 'start': 20, 'end': 28},
        ],
      },
    ]);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('listen-portion')));
    await t.pump();
    final played = backend.calls.lastWhere((c) => c.$1 == 'playClip').$2!;
    expect(played['from'], closeTo(4072 - 0.35, 1e-9));
    expect(played['to'], closeTo(4080 + 0.3, 1e-9));
    await t.pump(const Duration(seconds: 10));
  });

  test('an end of the portion set by hand is played where it was put', () {
    const lines = [PortionSentence('Not to.', 4062, 4072)];
    const span = ClipSpan(4052, 4172);
    expect(
      portionWindow(const Portion(4060, 4075), lines, span),
      const Portion(4060, 4075),
    );
  });

  testWidgets('where this is: a chapter of two lines has room above and below '
      'its words', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    final q = await lib.addQuote(
      QuoteDraft(
        text: 'Simplify, simplify.',
        workId: w.id,
        chapter: 'Where Economy Is Explained',
        location: '22',
      ),
    );
    await t.pumpWidget(
      ContextScope(
        source: _Lines(),
        child: MaterialApp(
          theme: buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown)),
          home: QuoteContextScreen(quote: q, work: w),
        ),
      ),
    );
    await t.pumpAndSettle();
    // the pill as drawn: the chip's own box also holds the room a finger gets
    final chip = t.getRect(
      find
          .descendant(
            of: find.byType(ActionChip),
            matching: find.byType(Material),
          )
          .first,
    );
    final words = t.getRect(
      find.descendant(of: find.byType(ActionChip), matching: find.byType(Text)),
    );
    expect(words.height, greaterThan(20), reason: 'it takes two lines');
    expect(words.top - chip.top, greaterThanOrEqualTo(5));
    expect(chip.bottom - words.bottom, greaterThanOrEqualTo(5));
  });

  testWidgets('where this is at twice the text size: no line of a wrapped '
      'chapter meets the outline', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final lib = MemoryLibrary();
    final w = await lib.addWork(const WorkDraft(title: 'Walden'));
    const chapter = 'The Chapter Where Economy Is Explained';
    final q = await lib.addQuote(
      QuoteDraft(
        text: 'Simplify, simplify.',
        workId: w.id,
        chapter: chapter,
        location: '22',
      ),
    );
    await t.pumpWidget(
      ContextScope(
        source: _Lines(),
        child: MaterialApp(
          // as the app draws it at this size: a chip's leading slot grows with the words
          theme: forTextScale(
            buildTheme(ColorScheme.fromSeed(seedColor: Colors.brown)),
            const TextScaler.linear(2),
          ),
          home: QuoteContextScreen(quote: q, work: w),
        ),
      ),
    );
    await t.pumpAndSettle();
    final pill = find
        .descendant(
          of: find.byType(ActionChip),
          matching: find.byType(Material),
        )
        .first;
    final rect = t.getRect(pill);
    // the outline as drawn, taken in by the width a letter must keep clear of it
    final inside = t
        .widget<Material>(pill)
        .shape!
        .getOuterPath(rect.deflate(3), textDirection: TextDirection.ltr);
    final words = find.descendant(
      of: find.byType(ActionChip),
      matching: find.textContaining(chapter),
    );
    final paragraph = t.renderObject<RenderParagraph>(
      find.descendant(of: words, matching: find.byType(RichText)),
    );
    final lines = paragraph.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: paragraph.text.toPlainText().length,
      ),
    );
    expect(lines.length, greaterThan(2), reason: 'it wraps');
    for (final line in lines) {
      final box = line.toRect().shift(paragraph.localToGlobal(Offset.zero));
      for (final corner in [
        box.topLeft,
        box.topRight,
        box.bottomLeft,
        box.bottomRight,
      ]) {
        expect(inside.contains(corner), isTrue, reason: '$corner in $rect');
      }
    }
    final glyph = t.getRect(find.byIcon(Ti.bookmark));
    expect(t.getRect(words).left - glyph.right, greaterThanOrEqualTo(10));
  });

  testWidgets('the native side is told the months in the app\'s language, '
      'and again when the language changes', (t) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeListenBackend();
    final player = ListenController(backend);
    final words = L10n(deviceLanguage: 'en');
    final prefs = ListenPrefs(
      scope: PreferenceScope(),
      player: player,
      words: words,
    );
    addTearDown(prefs.dispose);
    Iterable<String> sent() => backend.calls
        .where((c) => c.$1 == 'setSettings')
        .map((c) => '${c.$2!['monthNames']}');

    // nothing is pushed before the settings are read: it would be the defaults
    words.useServerFiles({'files': <String, Object?>{}});
    await t.pump();
    expect(sent(), isEmpty);

    await prefs.load();
    expect(sent().last.split('|'), hasLength(12));
    expect(sent().last, startsWith('January|February|'));

    await t.runAsync(() async {
      words.use('bn');
      await words.loaded;
    });
    await t.pump();
    expect(sent().last, startsWith('জানুয়ারি|ফেব্রুয়ারি|'));
  });
}
