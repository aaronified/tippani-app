import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/transfers.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/speech_models.dart';
import 'package:tippani/listen/speech/speech_model_engine.dart';
import 'package:tippani/listen/speech/speech_model_manager.dart';

import '../support/fake_speech_models.dart';

Capabilities _caps({bool feature = true}) => Capabilities(
  version: '3.13.0',
  apiRevision: 16,
  minClientRevision: 1,
  features: {if (feature) speechModelsFeature},
);

void main() {
  late Directory tmp;
  late FakeSpeechServer server;
  late int? free;
  late bool paired;
  Capabilities? caps;
  var changed = 0;
  late SpeechModelManager manager;
  Map<Object?, Object?>? testAnswer;

  Directory models() => Directory('${tmp.path}/speech_models');
  Directory modelDir([String id = whisperTinyId]) =>
      Directory('${models().path}/$id');

  SpeechModelManager make() => SpeechModelManager(
    storage: () async =>
        SpeechModelStorage(directory: models(), freeBytes: free),
    api: () => paired ? SpeechModelsApi(server.client()) : null,
    capabilities: () => caps,
    runTest: (id) async => testAnswer,
    onChanged: () async => changed++,
    respite: const Respite(
      patience: Duration(milliseconds: 150),
      firstWait: Duration(milliseconds: 5),
      longestWait: Duration(milliseconds: 20),
    ),
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('speech_models_test');
    server = FakeSpeechServer();
    free = null;
    paired = true;
    caps = _caps();
    changed = 0;
    testAnswer = null;
    manager = make();
  });

  tearDown(() {
    manager.dispose();
    tmp.deleteSync(recursive: true);
  });

  String sha(List<int> b) => sha256.convert(b).toString();

  group('download', () {
    test('fetches every file, checks the sums and becomes ready', () async {
      await manager.refresh();
      expect(manager.state, SpeechModelState.notDownloaded);
      await manager.download();
      expect(manager.issue, isNull);
      expect(manager.state, SpeechModelState.ready);
      expect(manager.progress, 1);
      for (final e in server.files.entries) {
        final f = File('${modelDir().path}/${e.key}');
        expect(sha(f.readAsBytesSync()), sha(e.value), reason: e.key);
        expect(File('${f.path}.part').existsSync(), isFalse);
      }
      expect(File('${models().path}/choice').readAsStringSync(), whisperTinyId);
      expect(changed, 1);
      // a new manager (a new run of the app) finds it ready without asking the server
      final again = make();
      addTearDown(again.dispose);
      server.down = true;
      await again.refresh();
      expect(again.state, SpeechModelState.ready);
    });

    test(
      'goes on from the half it has, asking for the rest with Range',
      () async {
        final enc = server.files['enc.onnx']!;
        modelDir().createSync(recursive: true);
        File('${modelDir().path}/enc.onnx.part')
            .writeAsBytesSync(enc.sublist(0, 1234));
        await manager.download();
        expect(manager.state, SpeechModelState.ready);
        final ask = server.fileRequests.firstWhere((r) => r.name == 'enc.onnx');
        expect(ask.range, 'bytes=1234-');
        expect(
          sha(File('${modelDir().path}/enc.onnx').readAsBytesSync()),
          sha(enc),
        );
      },
    );

    test(
      'a server that ignores Range sends the whole file and it is still right',
      () async {
        final enc = server.files['enc.onnx']!;
        server.ignoreRange = true;
        modelDir().createSync(recursive: true);
        File('${modelDir().path}/enc.onnx.part')
            .writeAsBytesSync(enc.sublist(0, 500));
        await manager.download();
        expect(manager.issue, isNull);
        expect(manager.state, SpeechModelState.ready);
        expect(File('${modelDir().path}/enc.onnx').lengthSync(), enc.length);
      },
    );

    test(
      'a cut connection is waited out and the download goes on from the part',
      () async {
        server.cutAfter = 1400;
        await manager.download();
        expect(manager.issue, isNull);
        expect(manager.state, SpeechModelState.ready);
        final asks = server.fileRequests
            .where((r) => r.name == 'enc.onnx')
            .map((r) => r.range)
            .toList();
        expect(asks.last, 'bytes=1400-');
      },
    );

    test(
      'a connection that stays cut fails as unreachable only after the respite',
      () async {
        server.cutEveryTime = 0;
        await manager.download();
        expect(manager.issue, SpeechModelIssue.unreachable);
        expect(manager.state, SpeechModelState.notDownloaded);
        expect(File('${modelDir().path}/enc.onnx.part').existsSync(), isTrue);
      },
    );

    test(
      'a file whose SHA-256 differs is thrown away and the model is not ready',
      () async {
        server.corrupt.add('dec.onnx');
        await manager.download();
        expect(manager.issue, SpeechModelIssue.checksum);
        expect(manager.state, SpeechModelState.notDownloaded);
        expect(File('${modelDir().path}/dec.onnx').existsSync(), isFalse);
        expect(File('${modelDir().path}/dec.onnx.part').existsSync(), isFalse);
        expect(File('${modelDir().path}/ready.json').existsSync(), isFalse);
        expect(changed, 0);
        // the next try, with the server right again, goes through
        server.corrupt.clear();
        await manager.download();
        expect(manager.state, SpeechModelState.ready);
      },
    );

    test(
      'cancel stops it, keeps no issue, and leaves the model not ready',
      () async {
        server.gate = Completer<void>();
        final job = manager.download();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(manager.state, SpeechModelState.downloading);
        manager.cancel();
        server.gate!.complete();
        await job;
        expect(manager.state, SpeechModelState.notDownloaded);
        expect(manager.issue, isNull);
        expect(File('${modelDir().path}/ready.json').existsSync(), isFalse);
        expect(File('${modelDir().path}/enc.onnx').existsSync(), isFalse);
        expect(changed, 0);
      },
    );

    test('a second download while one runs is the same job', () async {
      server.gate = Completer<void>();
      final a = manager.download();
      final b = manager.download();
      server.gate!.complete();
      await Future.wait([a, b]);
      expect(manager.state, SpeechModelState.ready);
      expect(
        server.fileRequests.where((r) => r.name == 'enc.onnx'),
        hasLength(1),
      );
    });

    test(
      'too little free space says how much it needs and fetches nothing',
      () async {
        free = 1000;
        await manager.download();
        expect(manager.issue, SpeechModelIssue.noSpace);
        expect(
          manager.neededBytes,
          3000 + 5000 + 700 + 1200 + SpeechModelManager.spaceMargin,
        );
        expect(server.fileRequests, isEmpty);
      },
    );

    test('the space already taken by a part is not asked for twice', () async {
      final dec = server.files['dec.onnx']!;
      modelDir().createSync(recursive: true);
      File('${modelDir().path}/dec.onnx.part').writeAsBytesSync(dec);
      free = 4900 + SpeechModelManager.spaceMargin;
      await manager.download();
      expect(manager.issue, isNull);
      expect(manager.state, SpeechModelState.ready);
    });
  });

  group('the server cannot give the model', () {
    test('a server too old to have the routes', () async {
      caps = _caps(feature: false);
      await manager.refresh();
      expect(manager.issue, SpeechModelIssue.serverTooOld);
      expect(manager.state, SpeechModelState.unavailable);
      await manager.download();
      expect(manager.issue, SpeechModelIssue.serverTooOld);
      expect(server.listRequests, 0);
      expect(server.fileRequests, isEmpty);
    });

    test('a model the server has not fetched yet', () async {
      server.state = 'absent';
      await manager.refresh();
      expect(manager.issue, SpeechModelIssue.notFetched);
      expect(manager.state, SpeechModelState.unavailable);
      await manager.download();
      expect(manager.issue, SpeechModelIssue.notFetched);
      expect(server.fileRequests, isEmpty);
    });

    test(
      'a model the server is fetching, and one it failed to fetch',
      () async {
        server.state = 'fetching';
        await manager.refresh();
        expect(manager.issue, SpeechModelIssue.fetching);
        server
          ..state = 'failed'
          ..message = 'disk full';
        await manager.refresh();
        expect(manager.issue, SpeechModelIssue.serverFailed);
        expect(manager.issueDetail, 'disk full');
        expect(manager.state, SpeechModelState.unavailable);
      },
    );

    test('a server that does not answer', () async {
      server.down = true;
      await manager.refresh();
      expect(manager.issue, SpeechModelIssue.unreachable);
      expect(manager.state, SpeechModelState.notDownloaded);
      server.down = false;
      await manager.refresh();
      expect(manager.issue, isNull);
    });

    test(
      'a phone that is not paired, and a server that has not answered yet',
      () async {
        paired = false;
        await manager.refresh();
        expect(manager.issue, SpeechModelIssue.notPaired);
        caps = null;
        await manager.refresh();
        expect(manager.issue, SpeechModelIssue.unreachable);
      },
    );
  });

  group('choice, remove and test', () {
    test('the bigger model is a separate choice that is kept', () async {
      expect(manager.chosenId, whisperTinyId);
      await manager.choose(whisperBaseId);
      expect(manager.chosenId, whisperBaseId);
      final again = make();
      addTearDown(again.dispose);
      await again.refresh();
      expect(again.chosenId, whisperBaseId);
      await manager.choose('whisper-large');
      expect(manager.chosenId, whisperBaseId);
    });

    test(
      'the download size is the server figure once it has answered',
      () async {
        expect(manager.sizeBytes, 104 * 1024 * 1024);
        await manager.refresh();
        expect(manager.sizeBytes, 3000 + 5000 + 700 + 1200);
      },
    );

    test(
      'remove deletes the files and the model is not ready any more',
      () async {
        await manager.download();
        expect(manager.state, SpeechModelState.ready);
        final before = changed;
        await manager.remove();
        expect(manager.state, SpeechModelState.notDownloaded);
        expect(modelDir().existsSync(), isFalse);
        expect(changed, before + 1);
      },
    );

    test('a half-deleted model is not ready', () async {
      await manager.download();
      File('${modelDir().path}/dec.onnx').deleteSync();
      await manager.refresh();
      expect(manager.state, SpeechModelState.notDownloaded);
    });

    test('test answers unavailable until the model is ready, then what the native test said', () async {
      expect((await manager.test()).available, isFalse);
      await manager.download();
      testAnswer = {
        'text': 'It is a truth.',
        'seconds': 1.5,
        'loadSeconds': 0.4,
        'peakMb': 380,
        'sentences': 1,
      };
      final r = await manager.test();
      expect(r.available, isTrue);
      expect(r.text, 'It is a truth.');
      expect(r.seconds, 1.5);
      expect(r.loadSeconds, 0.4);
      expect(r.peakMb, 380);
      expect(r.sentences, 1);
      testAnswer = null;
      expect((await manager.test()).error, 'model_load');
    });
  });
}
