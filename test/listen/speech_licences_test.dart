import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/listen/speech/speech_licences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the speech model parts are among the licences, with their texts',
    () async {
      registerSpeechLicences();
      final found = <String, String>{};
      await for (final e in LicenseRegistry.licenses) {
        for (final p in e.packages) {
          if ([
            'sherpa-onnx',
            'onnxruntime',
            'whisper',
            'silero-vad',
          ].contains(p)) {
            found[p] = e.paragraphs.map((x) => x.text).join('\n');
          }
        }
      }
      expect(
        found.keys,
        unorderedEquals([
          'sherpa-onnx',
          'onnxruntime',
          'whisper',
          'silero-vad',
        ]),
      );
      expect(found['sherpa-onnx'], contains('Apache License'));
      expect(found['onnxruntime'], contains('Permission is hereby granted'));
      expect(found['whisper'], contains('OpenAI'));
      expect(found['silero-vad'], contains('Silero Team'));
    },
  );
}
