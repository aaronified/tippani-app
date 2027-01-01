// Sharing a quote counts as seeing it: the server is told with `POST /review/seen`, as the web's share dialog tells
// it, and a share made with no server is told when the server answers. The share screen's own buttons are pressed;
// what is asserted is what reaches the server, or waits for it. The copy button on a quote says nothing, as on the web.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/harness/version.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/share/share_seen.dart';
import 'package:tippani/share/share_subject.dart';

import '../support/fake_server.dart';
import '../support/fake_sharer.dart';
import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  /// False when the reader backs out of choosing where the file goes.
  bool chooses = true;

  @override
  Future<bool> save(String fileName, Uint8List bytes) async => chooses;

  @override
  Future<PickedFile?> pick() async => null;
}

Work _work(WorkKind kind) => Work(
  id: 1,
  kind: kind,
  title: 'Walden',
  creator: 'Thoreau',
  year: 1854,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: 3,
);

Quote _quote({Work? work, int? serverId = 41, int id = 7}) => Quote(
  id: id,
  workId: work?.id,
  text: 'Simplify, simplify.',
  translation: '',
  language: '',
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: 'yellow',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
  serverId: serverId,
);

void main() {
  late FakeServer server;
  late AppController controller;
  late SettingsStore settings;

  Future<void> pair() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    server = FakeServer();
    settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    controller = AppController(settings, clientFactory: server.factory);
    await controller.load();
    await controller.pair('ABCD2345', 'My phone');
  }

  group('the share screen', () {
    late OfflineWrites writes;
    late FakeSharer sharer;
    late _Picker picker;
    var copies = true;

    Future<void> open(WidgetTester tester, ShareSubject subject) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ShareSeenScope(
          tell: tellSharedThrough(writes),
          child: sharer.around(
            MaterialApp(
              // a new screen each time it is opened, as a pushed one is
              key: UniqueKey(),
              home: ShareScreen(
                subject: subject,
                picker: picker,
                copy: (_) async {
                  if (!copies) throw Exception('no clipboard');
                },
                copyImage: (_, _) async => copies,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() async {
      await pair();
      writes = OfflineWrites(controller, settings);
      sharer = FakeSharer();
      picker = _Picker();
      copies = true;
    });

    Future<void> words(WidgetTester tester) async {
      await tester.tap(find.text('Plain text'));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    /// A picture is drawn in real time.
    Future<void> pressOnPicture(WidgetTester tester, Finder button) async {
      await tester.runAsync(() async {
        await tester.tap(button);
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
    }

    final share = find.widgetWithText(FilledButton, 'Share');
    final save = find.widgetWithText(FilledButton, 'Save');
    final copy = find.widgetWithText(FilledButton, 'Copy');
    final copyPicture = find.byTooltip('Copy picture');

    for (final (name, work, kind) in [
      ('a book quote', _work(WorkKind.book), 'book'),
      ('a film quote', _work(WorkKind.film), 'screen'),
      ('a game quote', _work(WorkKind.game), 'screen'),
      ('a standalone quote', null, 'utterance'),
    ]) {
      testWidgets('sharing $name as text is told as $kind', (tester) async {
        await open(tester, QuoteShare(_quote(work: work), work));
        await words(tester);
        await press(tester, share);
        expect(sharer.texts, hasLength(1));
        expect(server.reviewSeen, [
          {'kind': kind, 'id': 41},
        ]);
      });
    }

    for (final (name, button) in [('Copy', copy), ('Save', save)]) {
      testWidgets('$name of the words counts', (tester) async {
        await open(tester, QuoteShare(_quote(), null));
        await words(tester);
        await press(tester, button);
        expect(server.reviewSeen, [
          {'kind': 'utterance', 'id': 41},
        ]);
      });
    }

    for (final (name, button) in [
      ('Share', share),
      ('Copy', copyPicture),
      ('Save', save),
    ]) {
      testWidgets('$name of the picture counts', (tester) async {
        await open(tester, QuoteShare(_quote(), null));
        await pressOnPicture(tester, button);
        expect(server.reviewSeen, [
          {'kind': 'utterance', 'id': 41},
        ]);
      });
    }

    testWidgets('once each time the screen is opened', (tester) async {
      final subject = QuoteShare(_quote(), null);
      await open(tester, subject);
      await words(tester);
      await press(tester, share);
      await press(tester, copy);
      await press(tester, save);
      expect(server.reviewSeen, hasLength(1));
      await open(tester, subject);
      await words(tester);
      await press(tester, copy);
      expect(server.reviewSeen, hasLength(2));
    });

    for (final (name, picture, button) in [
      ('a sheet closed on the picture', true, share),
      ('a picture that could not be copied', true, copyPicture),
      ('a picture save backed out of', true, save),
      ('a sheet closed on the words', false, share),
      ('words that could not be copied', false, copy),
      ('a words save backed out of', false, save),
    ]) {
      testWidgets('$name does not count', (tester) async {
        sharer.dismiss = true;
        picker.chooses = false;
        copies = false;
        await open(tester, QuoteShare(_quote(), null));
        if (picture) {
          await pressOnPicture(tester, button);
        } else {
          await words(tester);
          await press(tester, button);
        }
        expect(server.reviewSeen, isEmpty);
        expect(writes.pending.value, 0);
      });
    }

    testWidgets('a quote the server does not have yet says nothing', (
      tester,
    ) async {
      await open(tester, QuoteShare(_quote(serverId: null), null));
      await words(tester);
      await press(tester, share);
      expect(sharer.texts, hasLength(1));
      expect(server.reviewSeen, isEmpty);
      expect(writes.pending.value, 0);
    });

    testWidgets('several quotes say nothing, as on the web', (tester) async {
      await open(
        tester,
        QuotesShare([_quote(), _quote(id: 8, serverId: 42)], const []),
      );
      await press(tester, share);
      expect(sharer.texts, hasLength(1));
      expect(server.reviewSeen, isEmpty);
    });

    testWidgets('with no server it waits, and goes when the server answers', (
      tester,
    ) async {
      server.unreachable = true;
      await open(tester, QuoteShare(_quote(), null));
      await words(tester);
      await press(tester, share);
      expect(sharer.texts, hasLength(1));
      expect(server.reviewSeen, isEmpty);
      expect(writes.pending.value, 1);
      server.unreachable = false;
      await tester.runAsync(writes.flush);
      expect(server.reviewSeen, [
        {'kind': 'utterance', 'id': 41},
      ]);
      expect(writes.pending.value, 0);
    });

    testWidgets('a server without the route: the share still works', (
      tester,
    ) async {
      var asked = 0;
      server.extra = (r, path) async {
        if (path != '/review/seen') return null;
        asked++;
        return http.Response('404 page not found', 404);
      };
      await open(tester, QuoteShare(_quote(), null));
      await words(tester);
      await press(tester, share);
      expect(asked, 1);
      expect(sharer.texts, hasLength(1));
      expect(writes.pending.value, 0, reason: 'not asked again');
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  // the whole app, opened as `main` opens it, with Android's own share sheet answered for
  group('the app', () {
    const sheet = MethodChannel('dev.fluttercommunity.plus/share');
    late MemoryLibrary lib;
    late String chosen;
    late int quoteId;
    late Harness harness;

    setUp(() async {
      await pair();
      // not the first start, so nothing is laid over the screen
      await settings.setLastSeenVersion(appVersion);
      lib = MemoryLibrary();
      final work = await lib.addWork(const WorkDraft(title: 'Walden'));
      final quote = await lib.addQuote(
        QuoteDraft(text: 'Simplify, simplify.', workId: work.id),
      );
      await lib.setWorkServerId(work.id, 3);
      await lib.setQuoteServerId(quote.id, 41);
      quoteId = quote.id;
      chosen = 'com.example.notes/.Send';
    });

    Future<void> openQuote(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(sheet, (_) async => chosen);
      addTearDown(() => messenger.setMockMethodCallHandler(sheet, null));
      harness = Harness.open(settings, controller, library: lib);
      await tester.pumpWidget(
        TippaniApp(controller: controller, harness: harness),
      );
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  QuoteScreen(store: lib, quoteId: quoteId, picker: _Picker()),
            ),
          );
      await tester.pumpAndSettle();
    }

    Future<void> shareWords(WidgetTester tester) async {
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plain text'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Share'));
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      harness.auto?.dispose();
      await tester.pump(const Duration(seconds: 30));
    }

    testWidgets('a quote sent through the share sheet is told to the server', (
      tester,
    ) async {
      await openQuote(tester);
      await shareWords(tester);
      expect(server.reviewSeen, [
        {'kind': 'book', 'id': 41},
      ]);
      await close(tester);
    });

    testWidgets('a share sheet closed without choosing is not', (tester) async {
      chosen = '';
      await openQuote(tester);
      await shareWords(tester);
      expect(server.reviewSeen, isEmpty);
      await close(tester);
    });

    testWidgets('the copy button on a quote says nothing, as on the web', (
      tester,
    ) async {
      await openQuote(tester);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(server.reviewSeen, isEmpty);
      await close(tester);
    });
  });
}
