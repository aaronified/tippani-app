import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/reader/kosync.dart';
import 'package:tippani/reader/kosync_screen.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reading_progress.dart';

// KOReader sync, as a reader meets it. What this knows, declared: the sync protocol's own addresses and headers (`/users/auth`,
// `/syncs/progress`, `x-auth-user`, `x-auth-key`), because they are KOReader's and another server has to understand them, and the
// answer to a known file ("939d…", worked out by KOReader's own algorithm in a script apart from this code).

const _account = KoSyncAccount(
  url: 'https://sync.example.org/',
  username: 'reader',
  password: 'secret',
  deviceId: 'PHONE',
);

void main() {
  test('a file is named by KOReader\'s partial MD5: samples at 0, 1 KiB, 4 KiB and 16 KiB, stopping where the file ends', () async {
    final dir = Directory.systemTemp.createTempSync('kosync');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/book.epub')
      ..writeAsBytesSync([
        for (var i = 0; i < 20000; i++) ((i * i) ~/ 7 + i ~/ 251) % 256,
      ]);
    expect(await partialMd5(f), '939d2f78bfc25c35d0efa26a87420a82');
    expect(await partialMd5(File('${dir.path}/none.epub')), isNull);
  });

  test('the account signs in with its user name and the MD5 of its password, and says whether the server took them', () async {
    late http.Request seen;
    final ok = KoSyncClient(
      _account,
      client: MockClient((r) async {
        seen = r;
        return http.Response('{"authorized":"OK"}', 200);
      }),
    );
    expect(await ok.authorize(), isTrue);
    expect(seen.url.toString(), 'https://sync.example.org/users/auth');
    expect(seen.headers['x-auth-user'], 'reader');
    expect(seen.headers['x-auth-key'], '5ebe2294ecd0e0f08eab7690d2a6ee69');
    expect(seen.headers['accept'], 'application/vnd.koreader.v1+json');
    final no = KoSyncClient(
      _account,
      client: MockClient((_) async => http.Response('', 401)),
    );
    expect(await no.authorize(), isFalse);
  });

  test('a place is sent with the document, the percentage, and this phone\'s id; one from this phone is not offered back', () async {
    final sent = <http.Request>[];
    final book = KoSyncBook(
      KoSyncClient(
        _account,
        client: MockClient((r) async {
          sent.add(r);
          if (r.method == 'GET') {
            return http.Response(
              jsonEncode({
                'document': 'abc',
                'percentage': 0.4,
                'progress': '/body/x',
                'device': 'KOReader',
                'device_id': 'THEIRS',
                'timestamp': 1800000000,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      ),
      'abc',
    );
    await book.put('epubcfi(/6/4)', 0.25, 'phone');
    final body = jsonDecode(sent.single.body) as Map;
    expect(sent.single.method, 'PUT');
    expect(sent.single.url.path, '/syncs/progress');
    expect(body, {
      'document': 'abc',
      'progress': 'epubcfi(/6/4)',
      'percentage': 0.25,
      'device': 'phone',
      'device_id': 'PHONE',
    });
    final there = await book.get();
    expect(there!.fraction, 0.4);
    expect(there.device, 'KOReader');
    expect(there.cfi, isEmpty, reason: 'an XPointer is not a CFI');
    expect(there.at.isUtc, isTrue);
    final mine = KoSyncBook(
      KoSyncClient(
        _account.copyWith(),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'percentage': 0.9, 'device_id': 'PHONE'}),
            200,
          ),
        ),
      ),
      'abc',
    );
    expect(await mine.get(), isNull);
  });

  group('in the reader', () {
    Future<(ReaderController, _Link, _Remote)> open({
      required RemotePlace? there,
      double at = 0.10,
      bool fails = false,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final link = _Link();
      final remote = _Remote(there, fails: fails);
      final c = ReaderController(
        link: link,
        memory: ReaderMemory(await SharedPreferences.getInstance()),
        bookKey: '1/EPUB',
      )..kosync = remote;
      c.onMessage(jsonEncode({'type': 'ready', 'title': 'H'}));
      c.onMessage(
        jsonEncode({
          'type': 'relocate',
          'fraction': at,
          'cfi': 'epubcfi(/6/2)',
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return (c, link, remote);
    }

    RemotePlace place(double f, {String cfi = ''}) => RemotePlace(
      cfi: cfi,
      fraction: f,
      device: 'KOReader',
      at: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    test('a place further on from another reader is offered, and continuing goes to its percentage', () async {
      final (c, link, _) = await open(there: place(0.6));
      expect(c.offer, isNotNull);
      expect(c.offer!.device, 'KOReader');
      link.calls.clear();
      await c.answerOffer(go: true);
      expect(link.calls, ['goToFraction']);
      expect(link.args.last, [0.6]);
      expect(c.offer, isNull);
    });

    test('a place within half a percent of here is not offered', () async {
      final (c, _, _) = await open(there: place(0.102));
      expect(c.offer, isNull);
    });

    test('no place on the server offers nothing', () async {
      final (c, _, _) = await open(there: null);
      expect(c.offer, isNull);
    });

    test('turning a page sends the new place, but only once the server has been looked at', () async {
      final (c, _, remote) = await open(there: null);
      c.onMessage(
        jsonEncode({
          'type': 'relocate',
          'fraction': 0.30,
          'cfi': 'epubcfi(/6/8)',
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(remote.sent, [('epubcfi(/6/8)', 0.30)]);
    });

    test('a server that could not be reached is never written over', () async {
      final (c, _, remote) = await open(there: null, fails: true);
      c.onMessage(
        jsonEncode({
          'type': 'relocate',
          'fraction': 0.30,
          'cfi': 'epubcfi(/6/8)',
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(remote.sent, isEmpty);
    });
  });

  group('the sync screen', () {
    Future<void> show(
      WidgetTester t,
      MemoryKoSyncSettings settings,
      http.Client client,
    ) async {
      await t.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        L10nScope(
          l10n: L10n(deviceLanguage: 'en'),
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).push<bool>(
                      MaterialPageRoute(
                        builder: (_) =>
                            KoSyncScreen(settings: settings, client: client),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    Future<void> fill(WidgetTester t, {String pass = 'secret'}) async {
      await t.enterText(
        find.byKey(const ValueKey('kosync-url')),
        'https://sync.example.org',
      );
      await t.enterText(find.byKey(const ValueKey('kosync-user')), 'reader');
      await t.enterText(find.byKey(const ValueKey('kosync-pass')), pass);
    }

    testWidgets('the account is kept once the server accepts it', (t) async {
      final settings = MemoryKoSyncSettings();
      await show(
        t,
        settings,
        MockClient((_) async => http.Response('{}', 200)),
      );
      await fill(t);
      await t.tap(find.byKey(const ValueKey('kosync-save')));
      await t.pumpAndSettle();
      final a = await settings.load();
      expect(a?.username, 'reader');
      expect(a?.password, 'secret');
      expect(a?.deviceId, hasLength(32));
      expect(
        find.byKey(const ValueKey('kosync-save')),
        findsNothing,
        reason: 'the screen closed',
      );
    });

    testWidgets('a refused password is said, and nothing is kept', (t) async {
      final settings = MemoryKoSyncSettings();
      await show(t, settings, MockClient((_) async => http.Response('', 401)));
      await fill(t, pass: 'wrong');
      await t.tap(find.byKey(const ValueKey('kosync-save')));
      await t.pumpAndSettle();
      expect(
        find.text('The server did not accept that username and password.'),
        findsOneWidget,
      );
      expect(await settings.load(), isNull);
    });

    testWidgets(
      'a server that cannot be reached is said, and an incomplete form is not sent',
      (t) async {
        final settings = MemoryKoSyncSettings();
        var calls = 0;
        await show(
          t,
          settings,
          MockClient((_) async {
            calls++;
            throw const SocketException('down');
          }),
        );
        await t.tap(find.byKey(const ValueKey('kosync-save')));
        await t.pumpAndSettle();
        expect(
          find.text('Fill in the address, the username and the password.'),
          findsOneWidget,
        );
        expect(calls, 0);
        await fill(t);
        await t.tap(find.byKey(const ValueKey('kosync-save')));
        await t.pumpAndSettle();
        expect(find.text('Could not reach the server.'), findsOneWidget);
        expect(await settings.load(), isNull);
      },
    );

    testWidgets('forgetting the account removes it', (t) async {
      final settings = MemoryKoSyncSettings()..account = _account;
      await show(
        t,
        settings,
        MockClient((_) async => http.Response('{}', 200)),
      );
      await t.tap(find.byKey(const ValueKey('kosync-remove')));
      await t.pumpAndSettle();
      expect(await settings.load(), isNull);
    });
  });
}

class _Link implements EngineLink {
  final calls = <String>[];
  final args = <List<Object?>>[];
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {
    calls.add(fn);
    args.add(a);
  }
}

class _Remote implements KoSyncRemote {
  _Remote(this.there, {this.fails = false});
  final RemotePlace? there;
  final bool fails;
  final sent = <(String, double)>[];

  @override
  Future<RemotePlace?> get() async {
    if (fails) throw const SocketException('down');
    return there;
  }

  @override
  Future<void> put(String cfi, double fraction, String device) async =>
      sent.add((cfi, fraction));
}
