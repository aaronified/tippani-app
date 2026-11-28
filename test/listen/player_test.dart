import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/abs/abs_models.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/player/listen_backend.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/player/player_state.dart';
import 'package:tippani/screens/listen/listen_format.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_listen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a snapshot from the native side', () {
    test('is read with its chapters and flags', () {
      final s = PlayerState.fromMap(snapshotOf(chapterIndex: 1))!;
      expect(s.itemId, 'li-1');
      expect(s.chapters, hasLength(2));
      expect(s.chapter!.title, 'Two');
      expect(s.chapter!.length, closeTo(547.1, 0.01));
      expect(s.error, isNull);
      expect(s.sleepRemaining, isNull);
    });

    test('with no item is no state', () {
      expect(PlayerState.fromMap({'itemId': ''}), isNull);
      expect(PlayerState.fromMap('nope'), isNull);
      expect(PlayerState.fromMap(null), isNull);
    });

    test('a nonsense speed reads as 1', () {
      expect(PlayerState.fromMap(snapshotOf(speed: 0))!.speed, 1);
    });

    test('errors are named', () {
      final raw = snapshotOf()..['error'] = 'unauthorised';
      expect(PlayerState.fromMap(raw)!.error, PlayerError.unauthorised);
      raw['error'] = 'weird';
      expect(PlayerState.fromMap(raw)!.error, PlayerError.other);
    });

    test('the position moves on between reports while it plays, by speed', () {
      final t0 = DateTime(2026, 11, 28, 12);
      final s = PlayerState.fromMap(snapshotOf(position: 100, speed: 2))!
          .stamped(t0);
      expect(
        s.positionAt(t0.add(const Duration(seconds: 3))),
        closeTo(106, 1e-9),
      );
      final paused = PlayerState.fromMap(
        snapshotOf(position: 100, playing: false),
      )!.stamped(t0);
      expect(paused.positionAt(t0.add(const Duration(seconds: 3))), 100);
    });

    test('the position never runs past the end', () {
      final t0 = DateTime(2026, 11, 28, 12);
      final s = PlayerState.fromMap(
        snapshotOf(position: 1147, duration: 1147.6),
      )!.stamped(t0);
      expect(s.positionAt(t0.add(const Duration(minutes: 5))), 1147.6);
    });
  });

  group('the controller', () {
    late FakeListenBackend backend;
    late ListenController c;

    setUp(() {
      backend = FakeListenBackend();
      c = ListenController(backend);
    });
    tearDown(() => c.dispose());

    test('mirrors what the native side sends', () async {
      expect(c.hasItem, isFalse);
      var heard = 0;
      c.addListener(() => heard++);
      backend.push(snapshotOf());
      await Future<void>.delayed(Duration.zero);
      expect(c.hasItem, isTrue);
      expect(c.playing, isTrue);
      expect(heard, 1);
      backend.push(null);
      await Future<void>.delayed(Duration.zero);
      expect(c.hasItem, isFalse);
    });

    test('asks for a snapshot when the app opens mid-book', () async {
      backend.snapshot = snapshotOf(playing: false);
      await c.refresh();
      expect(c.state!.playing, isFalse);
    });

    test('the buttons send the calls the native side expects', () async {
      await c.setAccount('phone');
      await c.play(itemId: 'li-1', title: 'T', author: 'A');
      await c.play(
        itemId: 'li-1',
        title: 'T',
        author: 'A',
        coverUrl: 'u',
        startSeconds: 12,
      );
      await c.pause();
      await c.resume();
      await c.seek(90);
      await c.jump(-10);
      await c.skipChapter(1);
      await c.setSpeed(1.2);
      await c.setSleepTimer(minutes: 15);
      await c.setSleepTimer(endOfChapter: true);
      await c.adjustSleepTimer(5);
      await c.cancelSleepTimer();
      expect(backend.calls[0].$1, 'setAccount');
      expect(backend.calls[0].$2, {'account': 'phone'});
      // a missing start or cover is left out, not sent as null
      expect(backend.calls[1].$2!.containsKey('startSeconds'), isFalse);
      expect(backend.calls[1].$2!.containsKey('coverUrl'), isFalse);
      expect(backend.calls[2].$2!['startSeconds'], 12);
      expect(backend.methods.sublist(3), [
        'pause',
        'resume',
        'seek',
        'jump',
        'skipChapter',
        'setSpeed',
        'setSleepTimer',
        'setSleepTimer',
        'adjustSleepTimer',
        'cancelSleepTimer',
      ]);
      expect(backend.calls[10].$2, {'endOfChapter': true});
    });

    test('the first play asks to show the notification, once, and plays whatever the answer', () async {
      const channel = MethodChannel('io.github.aaronified.tippani/permissions');
      var asked = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            asked++;
            return false;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      await c.play(itemId: 'li-1', title: 'T', author: 'A');
      await c.play(itemId: 'li-2', title: 'T', author: 'A');
      await Future<void>.delayed(Duration.zero);
      expect(asked, 1);
      expect(backend.methods.where((m) => m == 'play'), hasLength(2));
    });

    test('toggle pauses what plays and resumes what is paused', () async {
      backend.push(snapshotOf(playing: true));
      await Future<void>.delayed(Duration.zero);
      await c.toggle();
      backend.push(snapshotOf(playing: false));
      await Future<void>.delayed(Duration.zero);
      await c.toggle();
      expect(backend.methods, ['pause', 'resume']);
    });

    test('a bookmark returns the second and the title', () async {
      final r = await c.addBookmark('Note');
      expect(r, (time: 31, title: 'Marked'));
      expect(backend.calls.single.$2, {'title': 'Note'});
    });

    test('a refused call does not throw into a button', () async {
      final failing = ListenController(_Throwing());
      await failing.pause();
      expect(await failing.addBookmark(), isNull);
      failing.dispose();
    });

    test(
      'refreshTokens returns the vault entry the native side made',
      () async {
        backend.refreshed = const AbsConnection(
          serverUrl: 'https://abs.example',
          tokens: AbsTokens(
            access: 'new',
            refresh: 'r',
            userId: 'u',
            username: 'test',
          ),
        ).toJson();
        final got = await c.refreshTokens('phone', 'old');
        expect(got.tokens.access, 'new');
        expect(backend.calls.single.$2, {'account': 'phone', 'stale': 'old'});
      },
    );

    test(
      'a refused refresh token is unauthorised, a dead network is not',
      () async {
        final a = ListenController(_Throwing(code: 'unauthorised'));
        await expectLater(
          a.refreshTokens('p', 's'),
          throwsA(
            isA<AbsException>().having(
              (e) => e.failure,
              'failure',
              AbsFailure.unauthorised,
            ),
          ),
        );
        final n = ListenController(_Throwing(code: 'network'));
        await expectLater(
          n.refreshTokens('p', 's'),
          throwsA(
            isA<AbsException>().having(
              (e) => e.failure,
              'failure',
              AbsFailure.network,
            ),
          ),
        );
        a.dispose();
        n.dispose();
      },
    );
  });

  group('the player settings', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('start at the official app\'s defaults', () async {
      final p = ListenPrefs(scope: PreferenceScope());
      await p.load();
      expect(p.jumpBack, 10);
      expect(p.jumpForward, 10);
      expect(p.chapterTrack, isFalse);
      expect(p.totalTrack, isTrue);
      expect(p.scaleBySpeed, isTrue);
      expect(p.disableAutoRewind, isFalse);
    });

    test('are kept per account', () async {
      final scope = PreferenceScope();
      final p = ListenPrefs(scope: scope);
      await p.load();
      await p.setJumpBack(30);
      await scope.use('srv|ani');
      await p.load();
      // a new account starts from the phone's own, which carried the 30
      expect(p.jumpBack, 30);
      await p.setJumpBack(60);
      await scope.use(null);
      await p.load();
      expect(p.jumpBack, 30);
    });

    test('at least one bar stays on', () async {
      final p = ListenPrefs(scope: PreferenceScope());
      await p.load();
      await p.setTotalTrack(false);
      expect(p.chapterTrack, isTrue);
      expect(p.totalTrack, isFalse);
      await p.setChapterTrack(false);
      expect(p.totalTrack, isTrue);
      expect(p.chapterTrack, isFalse);
    });

    test('are sent to the native player on load and on change', () async {
      final backend = FakeListenBackend();
      final player = ListenController(backend);
      final p = ListenPrefs(scope: PreferenceScope(), player: player);
      await p.load();
      await p.setJumpForward(30);
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').toList();
      expect(sent, hasLength(2));
      expect(sent.last.$2!['jumpForwardSeconds'], 30);
      player.dispose();
    });
  });

  group('how times are written', () {
    test('a clock', () {
      expect(clock(0), '0:00');
      expect(clock(65.9), '1:05');
      expect(clock(3669), '1:01:09');
      expect(clock(-5), '0:00');
      expect(clock(double.nan), '0:00');
    });

    test('time is scaled by speed unless told not to', () {
      expect(atSpeed(600, 2), 300);
      expect(atSpeed(600, 2, scale: false), 600);
      expect(atSpeed(600, 0), 600);
    });

    test('jump labels read seconds, then minutes', () {
      expect(jumpLabel(10), '10s');
      expect(jumpLabel(60), '60s');
      expect(jumpLabel(120), '2m');
      expect(jumpLabel(300), '5m');
    });

    test('speeds read without a trailing zero', () {
      expect(speedLabel(1), '1x');
      expect(speedLabel(1.2), '1.2x');
      expect(speedLabel(1.25), '1.3x');
    });

    test('a new bookmark starts with the date and time', () {
      expect(
        bookmarkDefaultTitle(DateTime(2026, 11, 8, 14, 5)),
        'Nov 08, 2026 14:05',
      );
    });

    test('a position finds its chapter', () {
      const ch = [(start: 0.0, end: 600.5), (start: 600.5, end: 1147.6)];
      expect(chapterAt(ch, 0), 0);
      expect(chapterAt(ch, 600.5), 1);
      expect(chapterAt(ch, 2000), 1);
      expect(chapterAt(const [], 5), -1);
    });

    test('hours and minutes round to the minute', () {
      expect(hoursMinutes(3660), (hours: 1, minutes: 1));
      expect(hoursMinutes(29), (hours: 0, minutes: 0));
      expect(hoursMinutes(30), (hours: 0, minutes: 1));
    });
  });
}

class _Throwing implements ListenBackend {
  _Throwing({this.code = 'x'});
  final String code;
  @override
  Future<Object?> call(String method, [Map<String, Object?>? args]) =>
      Future.error(PlatformException(code: code));
  @override
  Stream<Object?> get states => const Stream.empty();
  @override
  Stream<Object?> get downloadStates => const Stream.empty();
  @override
  Stream<Object?> get bookmarkStates => const Stream.empty();
}
