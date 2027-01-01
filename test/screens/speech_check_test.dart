import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/speech/speech_check.dart';
import 'package:tippani/listen/speech/speech_model_engine.dart';
import 'package:tippani/listen/speech/speech_model_files.dart';
import 'package:tippani/screens/listen/speech_check_screen.dart';
import 'package:tippani/screens/settings/clips_page.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/material_surface.dart' show SurfaceCard;

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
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

SpeechModelOption _option(
  String id,
  int mb, {
  required bool installed,
  bool times = false,
  bool voices = false,
  bool multilingual = false,
  int updateMb = 0,
}) => SpeechModelOption(
  id: id,
  sizeBytes: mb * 1024 * 1024,
  language: 'en',
  installed: installed,
  features: SpeechModelFeatures(
    wordTimes: times,
    speakers: voices,
    multilingual: multilingual,
  ),
  updateBytes: updateMb * 1024 * 1024,
);

/// The model manager's face, in memory: a test sets what it reports and records what the screen asked of it.
class _Models extends ChangeNotifier implements SpeechModelController {
  _Models({this.state = SpeechModelState.notDownloaded, this.issue});

  @override
  SpeechModelState state;
  @override
  SpeechModelIssue? issue;
  @override
  String? issueDetail;
  @override
  String chosenId = whisperTinyId;
  @override
  int? neededBytes;
  @override
  double progress = 0.4;
  @override
  int sizeBytes = 104 * 1024 * 1024;
  @override
  List<SpeechModelOption> options = [
    _option(whisperTinyId, 104, installed: false),
    _option(whisperBaseId, 161, installed: false),
  ];
  final asked = <String>[];

  @override
  Future<void> refresh() async => asked.add('refresh');
  @override
  Future<void> choose(String id) async {
    asked.add('choose $id');
    chosenId = id;
    notifyListeners();
  }

  @override
  Future<void> update(String id) async => asked.add('update $id');
  @override
  Future<void> download() async => asked.add('download');
  @override
  void cancel() => asked.add('cancel');
  @override
  Future<void> remove() async => asked.add('remove');
  @override
  Future<SpeechModelTestResult> test() async => SpeechModelTestResult(
    available: state == SpeechModelState.ready,
    text: 'It is a truth',
    seconds: 1.5,
    sentences: 2,
    loadSeconds: 0.4,
    peakMb: 380,
  );
}

void main() {
  late FakeListenBackend backend;
  late ListenKit kit;

  Future<ListenKit> makeKit() async {
    final abs = (await connectedAbs(FakeAbs(), connected: false)).account;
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
    kit = await makeKit();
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
      kit = await makeKit();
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

    testWidgets('refused by Android: the fix opens the app settings', (
      t,
    ) async {
      await kit.prefs.setAllowOnlineSpeech(true);
      await kit.prefs.setSpeechResult(
        SpeechRoute.online,
        SpeechCheckResult(
          ok: false,
          at: DateTime(2026, 12, 6),
          error: 'permission',
        ),
      );
      await show(t);
      await t.tap(find.text('Open Android settings'));
      await t.pumpAndSettle();
      expect(backend.methods, contains('openAppSettings'));
    });

    testWidgets('any other failure offers no settings button', (t) async {
      await kit.prefs.setAllowOnlineSpeech(true);
      await kit.prefs.setSpeechResult(SpeechRoute.online, _res(false));
      await show(t);
      expect(find.text('Open Android settings'), findsNothing);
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
    testWidgets('says coming soon, honestly, with no Download and no Test', (
      t,
    ) async {
      await show(t);
      expect(pillText(t, "Tippani's own model"), 'Coming soon');
      expect(
        text("Tippani's own model is not in this version yet."),
        findsOneWidget,
      );
      expect(find.textContaining('Download'), findsNothing);
      // a model that is not in this version cannot be tested, so its row offers no button at all
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('speech-own')),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
        findsNothing,
      );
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

  // issue #333: on a plain card the three rows were the page's own colour in the dark
  testWidgets(
    'each route is on the app\'s raised card, as settings groups are',
    (t) async {
      await show(t);
      for (final row in ['speech-phone', 'speech-own', 'speech-online']) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(row)),
            matching: find.byType(SurfaceCard),
          ),
          findsOneWidget,
          reason: row,
        );
      }
    },
  );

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

  group("Tippani's own model, with a download", () {
    testWidgets('not downloaded: size, the two models and a Download button', (
      t,
    ) async {
      final models = _Models();
      await show(t, engine: models);
      expect(pillText(t, "Tippani's own model"), 'Not downloaded');
      expect(find.text('Small (tiny.en)'), findsOneWidget);
      expect(find.text('Bigger (base.en)'), findsOneWidget);
      expect(text('Download size: 104 MB'), findsOneWidget);
      await t.tap(find.text('Download'));
      expect(models.asked, contains('download'));
      await t.tap(find.text('Bigger (base.en)'));
      await t.pump();
      expect(models.chosenId, whisperBaseId);
    });

    testWidgets(
      'a server too old says to update it, to the one release that brings all it lacks',
      (t) async {
        final models = _Models(
          state: SpeechModelState.unavailable,
          issue: SpeechModelIssue.serverTooOld,
        );
        await show(t, engine: models);
        expect(pillText(t, "Tippani's own model"), 'Not on the server');
        expect(
          text(
            'Your Tippani server does not have speech models yet. '
            'Update it to 3.19 or newer.',
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('speech-own')),
            matching: find.text('Test'),
          ),
          findsNothing,
        );
        await t.tap(find.text('Check again'));
        expect(models.asked, contains('refresh'));
      },
    );

    testWidgets('a model the server has not fetched says an admin must', (
      t,
    ) async {
      await show(
        t,
        engine: _Models(
          state: SpeechModelState.unavailable,
          issue: SpeechModelIssue.notFetched,
        ),
      );
      expect(text('An admin must fetch it on the server'), findsOneWidget);
    });

    testWidgets('a fetch the server failed says its reason and an admin', (
      t,
    ) async {
      await show(
        t,
        engine: _Models(
          state: SpeechModelState.unavailable,
          issue: SpeechModelIssue.serverFailed,
        )..issueDetail = 'disk full',
      );
      expect(text('could not fetch this model (disk full)'), findsOneWidget);
      expect(text('An admin must fetch it again'), findsOneWidget);
    });

    testWidgets('a server that cannot be reached keeps Check again', (t) async {
      await show(t, engine: _Models(issue: SpeechModelIssue.unreachable));
      expect(text('could not be reached'), findsOneWidget);
      expect(find.text('Check again'), findsOneWidget);
    });

    testWidgets('no space and a wrong checksum are told in words', (t) async {
      final models = _Models(issue: SpeechModelIssue.noSpace)
        ..neededBytes = 200 * 1024 * 1024;
      await show(t, engine: models);
      expect(text('The download needs 200 MB free'), findsOneWidget);
      models
        ..issue = SpeechModelIssue.checksum
        ..notifyListeners();
      await t.pump();
      expect(text("did not match the server's checksum"), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
    });

    testWidgets(
      'downloading shows progress and Cancel, and nothing is greyed',
      (t) async {
        final models = _Models(state: SpeechModelState.downloading);
        await show(t, engine: models);
        expect(pillText(t, "Tippani's own model"), 'Downloading');
        expect(
          find.byKey(const ValueKey('speech-model-progress')),
          findsOneWidget,
        );
        expect(text('40% of 104 MB'), findsOneWidget);
        // every button on the row can be pressed while it downloads (ADR-0041)
        final row = find.byKey(const ValueKey('speech-own'));
        final buttons = find.descendant(
          of: row,
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        );
        expect(buttons, findsWidgets);
        for (final b in buttons.evaluate()) {
          expect((b.widget as ButtonStyleButton).onPressed, isNotNull);
        }
        await t.tap(find.text('Cancel'));
        expect(models.asked, contains('cancel'));
      },
    );

    testWidgets('ready: Remove model, a test with load time and memory', (
      t,
    ) async {
      final models = _Models(state: SpeechModelState.ready);
      await show(t, engine: models);
      expect(pillText(t, "Tippani's own model"), 'Ready');
      expect(find.text('Download'), findsNothing);
      await t.tap(testIn('speech-own'));
      await t.pumpAndSettle();
      expect(pillText(t, "Tippani's own model"), 'Works');
      expect(text('Heard: "It is a truth"'), findsOneWidget);
      expect(text('Took 1.5 s · 2 sentences with times'), findsOneWidget);
      expect(text('Loaded in 0.4 s · most memory used 380 MB'), findsOneWidget);
      await t.tap(find.text('Remove model'));
      expect(models.asked, contains('remove'));
    });

    testWidgets('a result from before the model was removed is not shown', (
      t,
    ) async {
      await kit.prefs.setSpeechResult(SpeechRoute.own, _res(true));
      await show(t, engine: _Models());
      expect(pillText(t, "Tippani's own model"), 'Not downloaded');
      expect(text('Heard:'), findsNothing);
    });

    testWidgets('testing before the download says to download first', (
      t,
    ) async {
      await show(t, engine: _Models());
      await t.tap(
        find.descendant(
          of: find.byKey(const ValueKey('speech-own')),
          matching: find.text('Test'),
        ),
      );
      await t.pumpAndSettle();
      expect(text('Download it first, then test it.'), findsOneWidget);
    });

    testWidgets("the screen takes the kit's model when none is passed", (
      t,
    ) async {
      final models = _Models(state: SpeechModelState.ready);
      kit = ListenKit(
        abs: kit.abs,
        player: kit.player,
        prefs: kit.prefs,
        speechModels: models,
      );
      await show(t, screen: SpeechCheckScreen(kit: kit));
      expect(pillText(t, "Tippani's own model"), 'Ready');
      expect(models.asked, contains('refresh'));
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

  testWidgets('Settings > Clips into words has the row that opens the speech '
      'check', (t) async {
    await show(t, screen: ClipsPage(kit: kit));
    await t.scrollUntilVisible(find.text('Try each way on a sample'), 200);
    await t.tap(find.text('Try each way on a sample'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('speech-phone')), findsOneWidget);
  });
}
