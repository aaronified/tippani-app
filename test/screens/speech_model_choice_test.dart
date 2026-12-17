import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/listen/speech/speech_model_manager.dart';
import 'package:tippani/screens/listen/speech_check_screen.dart';
import 'package:tippani/settings/preference_scope.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';
import '../support/fake_speech_models.dart';

/// What a reader does with the speech models: opens the speech settings, sees every model the server lists, chooses
/// one, downloads it and reads what it gives. The server is the in-memory fake and the files are real, in a temp folder.
void main() {
  late Directory tmp;
  late FakeSpeechServer server;
  late SpeechModelManager manager;
  late ListenKit kit;

  const tinyAttention = 'whisper-tiny-attention-int8';
  const withoutVoices = [
    'enc.onnx',
    'dec.onnx',
    'tokens.txt',
    'silero_vad.onnx',
  ];
  const voices = [
    'pyannote-segmentation-3-0.onnx',
    'wespeaker_en_voxceleb_resnet34.onnx',
  ];

  Directory models() => Directory('${tmp.path}/speech_models');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('speech_choice_test');
    server = FakeSpeechServer()
      ..addModel(tinyAttention, [
        'tiny-encoder.int8.onnx',
        'tiny-decoder.int8.onnx',
        'tiny-tokens.txt',
        'silero_vad.onnx',
        ...voices,
      ]);
    // the model the server always had also lists the voice pair now
    for (final n in voices) {
      server.files[n] = FakeSpeechServer.bytesFor(n, 300 + n.length);
    }
    manager = SpeechModelManager(
      storage: () async => SpeechModelStorage(directory: models()),
      api: () => SpeechModelsApi(server.client()),
      capabilities: () => Capabilities(
        version: '3.13.0',
        apiRevision: 16,
        minClientRevision: 1,
        features: {speechModelsFeature},
      ),
      runTest: (id) async => null,
    );
    final player = ListenController(FakeListenBackend());
    kit = ListenKit(
      abs: (await connectedAbs(FakeAbs(), connected: false)).account,
      player: player,
      prefs: ListenPrefs(scope: PreferenceScope(), player: player),
    );
    await kit.prefs.load();
  });

  tearDown(() {
    manager.dispose();
    tmp.deleteSync(recursive: true);
  });

  Future<void> show(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(800, 3000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: kit,
          editions: null,
          child: MaterialApp(
            home: SpeechCheckScreen(kit: kit, engine: manager),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  // The real file work runs outside the fake clock, so a press is followed by real waiting.
  Future<void> settle(WidgetTester t, [Finder? until]) async {
    for (var i = 0; i < (until == null ? 12 : 150); i++) {
      if (until != null && until.evaluate().isNotEmpty) return;
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump();
    }
  }

  testWidgets(
    'every model the server lists can be chosen, with its own words',
    (t) async {
      await t.runAsync(manager.refresh);
      await show(t);
      expect(find.text('Small (tiny.en)'), findsOneWidget);
      expect(find.text('Small (tiny, word times)'), findsOneWidget);
      expect(find.textContaining('Many languages'), findsOneWidget);
      // the default is still the one chosen
      expect(manager.chosenId, whisperTinyId);
      await t.tap(find.text('Small (tiny, word times)'));
      await settle(t);
      expect(manager.chosenId, tinyAttention);
      expect(File('${models().path}/choice').readAsStringSync(), tinyAttention);
    },
  );

  testWidgets('a downloaded model shows what its files give', (t) async {
    await t.runAsync(manager.refresh);
    await show(t);
    await t.tap(find.text('Small (tiny, word times)'));
    await settle(t);
    await t.tap(find.text('Download'));
    await settle(t, find.text('Word times'));
    expect(find.text('Word times'), findsOneWidget);
    expect(find.text('Speakers'), findsOneWidget);
    // the other model is not on the phone, so it claims nothing
    expect(
      find.byKey(const ValueKey('speech-chip-speakers-$whisperTinyId')),
      findsNothing,
    );
  });

  testWidgets(
    'a model fetched before the voice files is updated by fetching only those',
    (t) async {
      // the model as an older server gave it: no voice files, marked whole
      final old = Directory('${models().path}/$whisperTinyId')
        ..createSync(recursive: true);
      for (final n in withoutVoices) {
        File('${old.path}/$n').writeAsBytesSync(server.files[n]!);
      }
      File('${old.path}/ready.json').writeAsStringSync(
        withoutVoices.map((n) => '$n ${server.files[n]!.length}').join('\n'),
      );
      await t.runAsync(manager.refresh);
      await show(t);
      expect(
        find.byKey(const ValueKey('speech-chip-speakers-$whisperTinyId')),
        findsNothing,
      );
      expect(
        find.textContaining('before the voice files were added'),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('speech-update-$whisperTinyId')));
      await settle(
        t,
        find.byKey(const ValueKey('speech-chip-speakers-$whisperTinyId')),
      );
      expect(
        find.byKey(const ValueKey('speech-chip-speakers-$whisperTinyId')),
        findsOneWidget,
      );
      expect(
        find.textContaining('before the voice files were added'),
        findsNothing,
      );
      // nothing already on the phone came again
      expect(server.fileRequests.map((r) => r.name).toSet(), voices.toSet());
    },
  );
}
