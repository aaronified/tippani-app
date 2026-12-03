import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/abs_flow.dart';
import 'package:tippani/listen/abs/abs_token_store.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/speech/speech_check.dart';
import 'package:tippani/listen/speech/speech_model_engine.dart';
import 'package:tippani/screens/listen/listen_settings_screen.dart';
import 'package:tippani/screens/listen/speech_check_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';

class _Engine implements SpeechModelEngine {
  _Engine(this.state, [this.result = SpeechModelTestResult.unavailable]);

  @override
  final SpeechModelState state;
  final SpeechModelTestResult result;

  @override
  Future<SpeechModelTestResult> test() async => result;
}

SpeechCheckResult _res(bool ok) => SpeechCheckResult(
  ok: ok,
  at: DateTime(2026, 12, 2, 14, 5),
  text: ok ? 'call me' : null,
  error: ok ? null : 'no_speech',
);

void main() {
  late FakeListenBackend backend;
  late ListenKit kit;

  ListenKit makeKit() {
    final abs = AbsAccount(
      tokens: MemoryAbsTokenStore(),
      pending: MemoryAbsPendingStore(),
      account: () => 'phone',
      httpClient: FakeAbs().client,
    );
    final player = ListenController(backend);
    return ListenKit(
      abs: abs,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    kit = makeKit();
    await kit.prefs.load();
    backend.calls.clear();
  });

  Future<void> show(
    WidgetTester t, {
    SpeechModelEngine engine = const UnavailableSpeechModelEngine(),
    Widget? screen,
  }) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          child: MaterialApp(
            home: screen ?? SpeechCheckScreen(kit: kit, engine: engine),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder pillOf(String row) => find.byKey(ValueKey('$row pill'));
  String pillText(WidgetTester t, String row) =>
      (t.widget<Container>(pillOf(row)).child! as Text).data!;
  Finder testIn(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(FilledButton),
  );
  Finder text(String s) => find.textContaining(s);

  group('This phone', () {
    testWidgets('no English model says so, and the fix opens voice settings', (
      t,
    ) async {
      await show(t);
      expect(pillText(t, 'This phone'), 'No English model');
      expect(text('Speech service: Google'), findsOneWidget);
      expect(text('Model for English: not installed'), findsOneWidget);
      await t.tap(find.text('Open voice settings'));
      await t.pumpAndSettle();
      expect(backend.methods, contains('openVoiceSettings'));
    });

    testWidgets('an installed model reads as installed', (t) async {
      backend.speechStatusMap = {
        'availability': 'ondevice',
        'service': null,
        'language': 'en-US',
        'modelInstalled': true,
      };
      await show(t);
      expect(pillText(t, 'This phone'), 'English model installed');
      expect(text('Speech service: present'), findsOneWidget);
      expect(text('Model for English: installed'), findsOneWidget);
    });

    testWidgets('a phone that cannot say whether the model is there says so', (
      t,
    ) async {
      backend.speechStatusMap = {
        'availability': 'ondevice',
        'language': 'en-US',
        'modelInstalled': null,
      };
      await show(t);
      expect(pillText(t, 'This phone'), 'Model not known');
    });

    testWidgets('no speech service is a red pill with the Android 13 reason', (
      t,
    ) async {
      backend.speechStatusMap = {'availability': 'none', 'language': 'en-US'};
      await show(t);
      expect(pillText(t, 'This phone'), 'No speech service');
      expect(text('needs Android 13 or newer'), findsOneWidget);
    });

    testWidgets('an online-only service is named as such', (t) async {
      backend.speechStatusMap = {
        'availability': 'online_only',
        'language': 'en-US',
      };
      await show(t);
      expect(pillText(t, 'This phone'), 'Online only');
    });

    testWidgets('a failed test shows no match in words with its code', (
      t,
    ) async {
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pumpAndSettle();
      expect(pillText(t, 'This phone'), 'Failed');
      expect(
        text('The phone\'s service often cannot read audio it is handed'),
        findsOneWidget,
      );
      expect(text('Code: no_speech'), findsOneWidget);
      expect(find.text('Test again'), findsOneWidget);
      expect(backend.calls.last.$2, {'route': 'device'});
    });

    testWidgets('a test that hears words says Heard and works', (t) async {
      backend.speechTestMaps['device'] = {
        'text': 'call me Ishmael',
        'seconds': 2.4,
      };
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pumpAndSettle();
      expect(pillText(t, 'This phone'), 'Works');
      expect(text('Heard: "call me Ishmael"'), findsOneWidget);
      expect(text('Took 2.4 s'), findsOneWidget);
    });

    testWidgets('a missing model error is told in words', (t) async {
      backend.speechTestMaps['device'] = {'error': 'language', 'seconds': 0.3};
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pumpAndSettle();
      expect(text('no speech model for English'), findsOneWidget);
      expect(text('Code: language'), findsOneWidget);
    });

    testWidgets('the last result is kept and shown when the screen reopens', (
      t,
    ) async {
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pumpAndSettle();
      // a new app run: new objects, the same stored preferences
      kit = makeKit();
      await kit.prefs.load();
      await t.pumpWidget(const SizedBox());
      await show(t);
      expect(pillText(t, 'This phone'), 'Failed');
      expect(text('Tested 2'), findsOneWidget);
      expect(backend.methods.where((m) => m == 'speechTest').length, 1);
    });
  });

  group('Online, through the phone', () {
    testWidgets('off: says Off, and Test sends nothing and says why', (
      t,
    ) async {
      await show(t);
      expect(pillText(t, 'Online, through the phone'), 'Off');
      expect(text('Allowed: off'), findsOneWidget);
      await t.tap(testIn('speech-online'));
      await t.pumpAndSettle();
      expect(text('so nothing was sent'), findsOneWidget);
      expect(backend.methods, isNot(contains('speechTest')));
      expect(kit.prefs.speechResults, isEmpty);
    });

    testWidgets('Allow online turns the setting on and tells the player', (
      t,
    ) async {
      await show(t);
      await t.tap(find.text('Allow online'));
      await t.pumpAndSettle();
      expect(kit.prefs.allowOnlineSpeech, isTrue);
      expect(pillText(t, 'Online, through the phone'), 'On');
      expect(text('Allowed: on'), findsOneWidget);
      expect(find.text('Allow online'), findsNothing);
      final sent = backend.calls.where((c) => c.$1 == 'setSettings').last.$2!;
      expect(sent['allowOnlineSpeech'], isTrue);
    });

    testWidgets('allowed: Test uses the online route and tells no match', (
      t,
    ) async {
      await kit.prefs.setAllowOnlineSpeech(true);
      await show(t);
      await t.tap(testIn('speech-online'));
      await t.pumpAndSettle();
      expect(backend.calls.last.$1, 'speechTest');
      expect(backend.calls.last.$2?['route'], 'online');
      expect(pillText(t, 'Online, through the phone'), 'Failed');
      expect(text('online service answered no match'), findsOneWidget);
    });

    testWidgets('online success reads Works', (t) async {
      await kit.prefs.setAllowOnlineSpeech(true);
      backend.speechTestMaps['online'] = {
        'text': 'hello there',
        'seconds': 3.0,
      };
      await show(t);
      await t.tap(testIn('speech-online'));
      await t.pumpAndSettle();
      expect(pillText(t, 'Online, through the phone'), 'Works');
      expect(text('Heard: "hello there"'), findsOneWidget);
    });
  });

  group("Tippani's own model", () {
    testWidgets('says coming soon, honestly, with no Download button', (
      t,
    ) async {
      await show(t);
      expect(pillText(t, "Tippani's own model"), 'Coming soon');
      expect(
        text("Tippani's own model is not in this version yet."),
        findsOneWidget,
      );
      expect(find.textContaining('Download'), findsNothing);
      await t.tap(testIn('speech-own'));
      await t.pumpAndSettle();
      expect(text('Not available yet'), findsOneWidget);
      expect(kit.prefs.speechResults, isEmpty);
    });

    testWidgets('an engine that works shows words, seconds and sentences', (
      t,
    ) async {
      await show(
        t,
        engine: _Engine(
          SpeechModelState.ready,
          const SpeechModelTestResult(
            available: true,
            text: 'call me Ishmael',
            seconds: 3.1,
            sentences: 2,
          ),
        ),
      );
      expect(pillText(t, "Tippani's own model"), 'Ready');
      await t.tap(testIn('speech-own'));
      await t.pumpAndSettle();
      expect(pillText(t, "Tippani's own model"), 'Works');
      expect(text('Heard: "call me Ishmael"'), findsOneWidget);
      expect(text('Took 3.1 s · 2 sentences with times'), findsOneWidget);
    });

    testWidgets('the stub engine reports unavailable', (t) async {
      const engine = UnavailableSpeechModelEngine();
      expect(engine.state, SpeechModelState.unavailable);
      expect((await engine.test()).available, isFalse);
    });
  });

  group('the screen never locks', () {
    testWidgets('a test in progress says so while other rows stay usable', (
      t,
    ) async {
      backend.speechGate = Completer<void>();
      await kit.prefs.setAllowOnlineSpeech(true);
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pump();
      expect(text('Testing with the saved sample'), findsOneWidget);
      // the other tests and the fix buttons are live while it waits
      expect(
        t.widget<FilledButton>(testIn('speech-online')).onPressed,
        isNotNull,
      );
      expect(
        t.widget<FilledButton>(testIn('speech-phone')).onPressed,
        isNotNull,
      );
      await t.tap(find.text('Open voice settings'));
      await t.tap(testIn('speech-phone')); // pressed again: ignored, not queued
      backend.speechGate!.complete();
      await t.pumpAndSettle();
      expect(backend.methods.where((m) => m == 'speechTest').length, 1);
      expect(text('Testing with the saved sample'), findsNothing);
      expect(backend.methods, contains('openVoiceSettings'));
    });
  });

  group('Will use', () {
    testWidgets('nothing yet names the missing model as the fix', (t) async {
      await show(t);
      expect(
        text("Will use: nothing yet. Install the phone's English model"),
        findsOneWidget,
      );
    });

    testWidgets('nothing yet, with the model there, says to press Test', (
      t,
    ) async {
      backend.speechStatusMap = {
        'availability': 'ondevice',
        'language': 'en-US',
        'modelInstalled': true,
      };
      await show(t);
      expect(text('Will use: nothing yet. Press Test'), findsOneWidget);
    });

    testWidgets('a phone test that heard words makes it the phone', (t) async {
      backend.speechTestMaps['device'] = {'text': 'hello', 'seconds': 1.0};
      await show(t);
      await t.tap(testIn('speech-phone'));
      await t.pumpAndSettle();
      expect(text("Will use: this phone's speech service"), findsOneWidget);
    });

    testWidgets('online passed but not allowed does not count', (t) async {
      await kit.prefs.setSpeechResult(SpeechRoute.online, _res(true));
      await show(t);
      expect(text('Will use: nothing yet'), findsOneWidget);
    });

    testWidgets('online passed and allowed is used', (t) async {
      await kit.prefs.setSpeechResult(SpeechRoute.online, _res(true));
      await kit.prefs.setAllowOnlineSpeech(true);
      await show(t);
      expect(text('Will use: online, through the phone'), findsOneWidget);
    });

    testWidgets("Tippani's own model beats the phone when it works", (t) async {
      await kit.prefs.setSpeechResult(SpeechRoute.phone, _res(true));
      await kit.prefs.setSpeechResult(SpeechRoute.own, _res(true));
      await show(t, engine: _Engine(SpeechModelState.ready));
      expect(text("Will use: Tippani's own model"), findsOneWidget);
    });

    testWidgets('a kept own-model result is ignored by a version with none', (
      t,
    ) async {
      await kit.prefs.setSpeechResult(SpeechRoute.own, _res(true));
      await show(t);
      expect(text('Will use: nothing yet'), findsOneWidget);
      expect(pillText(t, "Tippani's own model"), 'Coming soon');
    });

    test('the rule, route by route', () {
      SpeechRoute? rule({
        bool own = false,
        bool phone = false,
        bool online = false,
        bool ownReady = true,
        bool allow = true,
      }) => speechWillUse(
        results: {
          SpeechRoute.own: own ? _res(true) : _res(false),
          SpeechRoute.phone: phone ? _res(true) : null,
          SpeechRoute.online: online ? _res(true) : null,
        },
        ownReady: ownReady,
        allowOnline: allow,
      );
      expect(rule(own: true, phone: true, online: true), SpeechRoute.own);
      expect(rule(phone: true, online: true), SpeechRoute.phone);
      expect(rule(online: true), SpeechRoute.online);
      expect(rule(online: true, allow: false), isNull);
      expect(rule(own: true, ownReady: false), isNull);
      expect(rule(), isNull);
    });
  });

  testWidgets('Settings > Bookmarks has the Speech check row that opens it', (
    t,
  ) async {
    await show(t, screen: ListenSettingsScreen(kit: kit));
    await t.scrollUntilVisible(find.text('Speech check'), 200);
    await t.tap(find.text('Speech check'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('speech-phone')), findsOneWidget);
  });
}
