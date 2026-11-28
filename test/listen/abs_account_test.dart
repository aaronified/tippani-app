import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/abs/pkce.dart';

import '../support/fake_abs.dart';

const _url = 'https://abs.example';

void main() {
  late FakeAbs server;
  late MemoryAbsTokenStore tokens;
  late MemoryAbsPendingStore pending;
  late DateTime now;
  late String who;
  var n = 0;

  AbsAccount make() => AbsAccount(
    tokens: tokens,
    pending: pending,
    account: () => who,
    httpClient: server.client,
    now: () => now,
    pkce: () => Pkce('verifier-${++n}', 'challenge-$n', 'state-$n'),
  );

  setUp(() {
    server = FakeAbs();
    tokens = MemoryAbsTokenStore();
    pending = MemoryAbsPendingStore();
    now = DateTime(2026, 11, 28, 12);
    who = 'phone';
    n = 0;
  });

  group('the address', () {
    test('a bare host is checked as https', () async {
      final r = await make().check('abs.example');
      expect(r.url, _url);
      expect(r.status.hasOpenId, isTrue);
      expect(r.status.hasPassword, isTrue);
    });

    test('plain http outside a private network is refused before a call', () {
      expect(
        () => AbsAccount.checkedAddress('http://abs.example.org'),
        throwsA(
          isA<AbsRefused>().having((e) => e.why, 'why', AbsRefusal.cleartext),
        ),
      );
      expect(
        AbsAccount.checkedAddress('http://192.168.1.20:13378'),
        isNotEmpty,
      );
    });

    test('something that is not an address is refused', () {
      expect(
        () => AbsAccount.checkedAddress('   '),
        throwsA(isA<AbsRefused>()),
      );
    });

    test('a server that is not Audiobookshelf says so', () async {
      server.isAbs = false;
      await expectLater(
        make().check(_url),
        throwsA(
          isA<AbsException>().having(
            (e) => e.failure,
            'failure',
            AbsFailure.badResponse,
          ),
        ),
      );
    });
  });

  group('password sign-in', () {
    test('keeps the sign-in in the vault for the account in use', () async {
      final a = make();
      await a.signInWithPassword(_url, 'test', '1234');
      expect(a.signedIn, isTrue);
      expect(a.username, 'test');
      expect((await tokens.read('phone'))!.serverUrl, _url);
      expect(await tokens.read('someone-else'), isNull);
    });

    test('a wrong password signs nobody in and tries once', () async {
      final a = make();
      await expectLater(
        a.signInWithPassword(_url, 'test', 'wrong'),
        throwsA(isA<AbsException>()),
      );
      expect(a.signedIn, isFalse);
      expect(await tokens.read('phone'), isNull);
      expect(server.calls.where((c) => c == 'POST /login'), hasLength(1));
    });

    test('sign-out forgets it', () async {
      final a = make();
      await a.signInWithPassword(_url, 'test', '1234');
      await a.signOut();
      expect(a.signedIn, isFalse);
      expect(await tokens.read('phone'), isNull);
    });
  });

  group('the sign-in is read back for the account in use', () {
    test('a new object finds the stored sign-in', () async {
      await make().signInWithPassword(_url, 'test', '1234');
      final again = make();
      expect(again.signedIn, isFalse);
      await again.load();
      expect(again.signedIn, isTrue);
      expect(again.serverUrl, _url);
    });

    test('another account sees none, and the first is still there', () async {
      final a = make();
      await a.signInWithPassword(_url, 'test', '1234');
      who = 'srv|ani';
      await a.load();
      expect(a.signedIn, isFalse);
      who = 'phone';
      await a.load();
      expect(a.signedIn, isTrue);
    });

    test('a rotated token pair is written back to the vault', () async {
      final a = make();
      await a.signInWithPassword(_url, 'test', '1234');
      final before = (await tokens.read('phone'))!.tokens.refresh;
      server.expireAccess = true;
      await a.client()!.libraries();
      final after = (await tokens.read('phone'))!.tokens.refresh;
      expect(after, isNot(before));
    });
  });

  group('browser sign-in', () {
    test(
      'begin keeps a flow and returns the identity provider address',
      () async {
        final a = make();
        final go = await a.beginBrowserSignIn(_url);
        expect(go.host, 'au.example');
        expect(go.queryParameters['state'], 'state-1');
        final flow = (await pending.read())!;
        expect(flow.verifier, 'verifier-1');
        expect(flow.cookie, contains('auth_cb=abc123'));
        expect(await a.awaitingReturn(), isTrue);
      },
    );

    test('the right link finishes the sign-in and spends the flow', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      final used = await a.handleReturnLink(
        Uri.parse('tippani://oauth/abs?code=good-code&state=state-1'),
      );
      expect(used, isTrue);
      expect(a.signedIn, isTrue);
      expect(await pending.read(), isNull);
      expect(await tokens.read('phone'), isNotNull);
    });

    test('a link with no flow pending is ignored', () async {
      final a = make();
      final used = await a.handleReturnLink(
        Uri.parse('tippani://oauth/abs?code=good-code&state=state-1'),
      );
      expect(used, isFalse);
      expect(a.signedIn, isFalse);
      expect(server.calls, isEmpty);
    });

    test('a link with the wrong state is ignored and the flow stays', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      final used = await a.handleReturnLink(
        Uri.parse('tippani://oauth/abs?code=good-code&state=forged'),
      );
      expect(used, isFalse);
      expect(a.signedIn, isFalse);
      expect(await pending.read(), isNotNull);
      expect(server.calls.where((c) => c.contains('callback')), isEmpty);
    });

    test('a link with no state is ignored', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      expect(
        await a.handleReturnLink(
          Uri.parse('tippani://oauth/abs?code=good-code'),
        ),
        isFalse,
      );
    });

    test('a flow older than ten minutes is dropped', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      now = now.add(const Duration(minutes: 11));
      expect(
        await a.handleReturnLink(
          Uri.parse('tippani://oauth/abs?code=good-code&state=state-1'),
        ),
        isFalse,
      );
      expect(await pending.read(), isNull);
      expect(await a.awaitingReturn(), isFalse);
    });

    test('another address on the scheme is not ours', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      expect(
        await a.handleReturnLink(
          Uri.parse('tippani://oauth/grimmory?code=good-code&state=state-1'),
        ),
        isFalse,
      );
      expect(AbsAccount.isReturnLink(Uri.parse('https://oauth/abs')), isFalse);
    });

    test('the identity provider refusing ends the flow', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      expect(
        await a.handleReturnLink(
          Uri.parse('tippani://oauth/abs?error=access_denied&state=state-1'),
        ),
        isFalse,
      );
      expect(await pending.read(), isNull);
    });

    test('a refused code throws and still spends the flow', () async {
      final a = make();
      await a.beginBrowserSignIn(_url);
      await expectLater(
        a.handleReturnLink(
          Uri.parse('tippani://oauth/abs?code=stale&state=state-1'),
        ),
        throwsA(isA<AbsException>()),
      );
      expect(await pending.read(), isNull);
      expect(a.signedIn, isFalse);
    });

    test('a server that does not list the redirect is forbidden', () async {
      server.allowedRedirects = ['audiobookshelf://oauth'];
      await expectLater(
        make().beginBrowserSignIn(_url),
        throwsA(
          isA<AbsException>().having(
            (e) => e.failure,
            'failure',
            AbsFailure.forbidden,
          ),
        ),
      );
      expect(await pending.read(), isNull);
    });
  });

  group('the pending flow as text', () {
    test('survives a round trip', () {
      const f = AbsPendingFlow(
        serverUrl: _url,
        state: 's',
        verifier: 'v',
        cookie: 'c=1',
        startedAt: 5,
      );
      final back = AbsPendingFlow.fromJson(f.toJson())!;
      expect(back.state, 's');
      expect(back.verifier, 'v');
      expect(back.startedAt, 5);
    });

    test('junk reads as nothing', () {
      expect(AbsPendingFlow.fromJson('nope'), isNull);
      expect(AbsPendingFlow.fromJson('{"state":"s"}'), isNull);
      expect(AbsPendingFlow.fromJson(null), isNull);
    });
  });

  test('a token pair from a login carries the user\'s name', () async {
    final a = make();
    await a.signInWithPassword(_url, 'test', '1234');
    final AbsConnection c = (await tokens.read('phone'))!;
    expect(c.tokens.username, 'test');
  });
}
