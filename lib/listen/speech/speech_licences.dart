import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Lists what Tippani's own speech model is made of among the app's open-source licences (Settings, the version line at the
/// bottom), the way `registerTablerLicence` does for the icons. The texts are in `assets/licences/`.
///
/// - sherpa-onnx (Apache-2.0): the engine that runs the model.
/// - onnxruntime (MIT): the runtime sherpa-onnx's native library bundles.
/// - OpenAI Whisper (the model weights; the Hugging Face card of `openai/whisper-tiny.en` says Apache-2.0, the project's
///   repository says MIT): the model itself, downloaded from the server and not part of the APK.
/// - Silero VAD (MIT): the voice detector in front of Whisper.
void registerSpeechLicences() {
  const entries = [
    (
      'sherpa-onnx (https://github.com/k2-fsa/sherpa-onnx), Apache-2.0',
      'sherpa-onnx',
      'sherpa-onnx.txt',
    ),
    (
      'onnxruntime (https://github.com/microsoft/onnxruntime), MIT',
      'onnxruntime',
      'onnxruntime.txt',
    ),
    (
      'OpenAI Whisper model (https://github.com/openai/whisper), MIT; its model card says Apache-2.0',
      'whisper',
      'whisper.txt',
    ),
    (
      'Silero VAD (https://github.com/snakers4/silero-vad), MIT',
      'silero-vad',
      'silero-vad.txt',
    ),
  ];
  for (final (title, package, file) in entries) {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString('assets/licences/$file');
      yield LicenseEntryWithLineBreaks([package], '$title\n\n$text');
    });
  }
}
