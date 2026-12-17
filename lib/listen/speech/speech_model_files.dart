/// What a speech model gives the reader, read from the model's id and the files its folder holds. The Kotlin side's
/// `ModelCapabilities` is the same rule, so the chips in the settings say what the transcriber will really do.
///
/// Speakers need the two voice models next to the Whisper files (a segmentation model and a speaker embedding model,
/// found by words in their names). Word times need a Whisper export with attention outputs; nothing in a file's name
/// says so, so the server names such a model `...-attention-...` and the id carries it. A model with neither gives
/// sentence times and no voices.
class SpeechModelFeatures {
  const SpeechModelFeatures({
    required this.wordTimes,
    required this.speakers,
    required this.multilingual,
  });

  final bool wordTimes;
  final bool speakers;

  /// True unless the model is an OpenAI `.en` export, which reads English only.
  final bool multilingual;

  static const _speakerHints = [
    'speaker',
    'embedding',
    'titanet',
    'voxceleb',
    'eres2net',
    'campplus',
  ];

  static bool _isPart(String n) => n.endsWith('.part');

  static bool _plain(String n) => n.endsWith('.onnx') && !_isPart(n);

  /// True when [names] hold both voice models (a half-fetched `.part` counts for nothing).
  static bool hasVoicePair(Iterable<String> names) {
    final rest = [
      for (final n in names)
        if (_plain(n) &&
            !n.toLowerCase().contains('encoder') &&
            !n.toLowerCase().contains('decoder') &&
            !n.toLowerCase().contains('silero'))
          n.toLowerCase(),
    ];
    final seg = rest.where((n) => n.contains('segmentation')).firstOrNull;
    if (seg == null) return false;
    return rest.any((n) => n != seg && _speakerHints.any(n.contains));
  }

  static final _englishOnly = RegExp(r'\.en[-.]');

  static SpeechModelFeatures of(String id, Iterable<String> names) {
    final encoder = names
        .where((n) => _plain(n) && n.toLowerCase().contains('encoder'))
        .firstOrNull;
    return SpeechModelFeatures(
      wordTimes: id.toLowerCase().contains('attention'),
      speakers: hasVoicePair(names),
      multilingual: encoder != null && !_englishOnly.hasMatch(encoder),
    );
  }
}
