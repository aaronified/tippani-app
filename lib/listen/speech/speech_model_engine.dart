/// Where Tippani's own speech model stands on this phone.
enum SpeechModelState { notDownloaded, downloading, ready, unavailable }

/// What a test of the model found. [available] is false when there is no model to test.
class SpeechModelTestResult {
  const SpeechModelTestResult({
    required this.available,
    this.text,
    this.seconds = 0,
    this.sentences = 0,
  });

  /// The honest answer of a version that has no model.
  static const unavailable = SpeechModelTestResult(available: false);

  final bool available;

  /// The words heard in the saved sample.
  final String? text;

  /// How long the model took, and how many sentences came back with times.
  final double seconds;
  final int sentences;
}

/// Tippani's own speech model: a model the phone downloads once from the Tippani server and runs itself, so words come
/// with sentence times and no phone speech service is needed. This is only the shape the Speech check screen draws;
/// the model, its download and its engine arrive in later changes (ADR-0050).
abstract class SpeechModelEngine {
  SpeechModelState get state;

  /// Runs the model on the saved sample and says what it heard, how long it took and how many sentences it timed.
  Future<SpeechModelTestResult> test();
}

/// The engine of a version with no model: always unavailable, and says so.
class UnavailableSpeechModelEngine implements SpeechModelEngine {
  const UnavailableSpeechModelEngine();

  @override
  SpeechModelState get state => SpeechModelState.unavailable;

  @override
  Future<SpeechModelTestResult> test() async =>
      SpeechModelTestResult.unavailable;
}
