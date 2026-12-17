import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/listen/speech/speech_model_files.dart';

void main() {
  const voices = [
    'pyannote-segmentation-3-0.onnx',
    'wespeaker_en_voxceleb_resnet34.onnx',
  ];
  const english = [
    'tiny.en-encoder.int8.onnx',
    'tiny.en-decoder.int8.onnx',
    'tiny.en-tokens.txt',
    'silero_vad.onnx',
  ];

  test('an English model without the voice pair gives sentence times only', () {
    final f = SpeechModelFeatures.of('whisper-tiny.en-int8', english);
    expect(f.speakers, isFalse);
    expect(f.wordTimes, isFalse);
    expect(f.multilingual, isFalse);
  });

  test('the attention model with the pair gives both, in any language', () {
    final f = SpeechModelFeatures.of('whisper-tiny-attention-int8', [
      'tiny-encoder.int8.onnx',
      'tiny-decoder.int8.onnx',
      'tiny-tokens.txt',
      'silero_vad.onnx',
      ...voices,
    ]);
    expect(f.speakers, isTrue);
    expect(f.wordTimes, isTrue);
    expect(f.multilingual, isTrue);
  });

  test('one voice file, or a half-fetched one, is not a pair', () {
    expect(
      SpeechModelFeatures.of('whisper-tiny.en-int8', [
        ...english,
        voices[0],
      ]).speakers,
      isFalse,
    );
    expect(
      SpeechModelFeatures.of('whisper-tiny.en-int8', [
        ...english,
        voices[0],
        '${voices[1]}.part',
      ]).speakers,
      isFalse,
    );
    expect(
      SpeechModelFeatures.of('whisper-tiny.en-int8', [
        ...english,
        ...voices,
      ]).speakers,
      isTrue,
    );
  });
}
