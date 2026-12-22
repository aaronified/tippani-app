import 'package:flutter/foundation.dart' show Listenable;

import 'speech_model_files.dart';

/// Where Tippani's own speech model stands on this phone.
enum SpeechModelState { notDownloaded, downloading, ready, unavailable }

/// What a test of the model found. [available] is false when there is no model to test.
class SpeechModelTestResult {
  const SpeechModelTestResult({
    required this.available,
    this.text,
    this.seconds = 0,
    this.sentences = 0,
    this.loadSeconds = 0,
    this.peakMb = 0,
    this.error,
  });

  /// The honest answer of a version that has no model.
  static const unavailable = SpeechModelTestResult(available: false);

  final bool available;

  /// The words heard in the saved sample.
  final String? text;

  /// How long the model took, and how many sentences came back with times.
  final double seconds;
  final int sentences;

  /// How long loading the model took, and the most memory the app used while it ran (megabytes).
  final double loadSeconds;
  final int peakMb;

  /// A short code when the model could not run (`model_load`, `model_files`, `decode`); never words.
  final String? error;
}

/// Tippani's own speech model: a model the phone downloads once from the Tippani server and runs itself, so words come
/// with sentence times and no phone speech service is needed (ADR-0051). This is the shape the Speech check screen
/// draws; [SpeechModelController] is the engine that has a download behind it, and [UnavailableSpeechModelEngine] the
/// one a build without it uses.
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

/// Why the model is not on the phone, in the cases the Speech check screen says in words.
enum SpeechModelIssue {
  /// The server does not have the speech model routes (it is older than `ServerFeature.speechModels.since`).
  serverTooOld,

  /// The server did not answer.
  unreachable,

  /// The phone is not paired with a server.
  notPaired,

  /// The server has never fetched this model: an admin must fetch it there.
  notFetched,

  /// The server is fetching it now.
  fetching,

  /// The server tried to fetch it and failed (its own words are in [SpeechModelController.issueDetail]).
  serverFailed,

  /// Too little free space on the phone ([SpeechModelController.neededBytes] says how much it needs).
  noSpace,

  /// A downloaded file did not match the server's SHA-256 and was thrown away.
  checksum,

  /// Anything else that stopped the download; what was downloaded is kept and the next try goes on from it.
  failed,
}

/// One model the reader can choose: what the server lists, plus what is on the phone.
class SpeechModelOption {
  const SpeechModelOption({
    required this.id,
    required this.sizeBytes,
    required this.language,
    required this.installed,
    required this.features,
    this.updateBytes = 0,
  });

  final String id;

  /// The download size: the server's figure, else the planned one, else 0 when nothing says.
  final int sizeBytes;

  /// The language the server lists for it (`en`), or empty.
  final String language;
  final bool installed;

  /// From the files the folder holds when [installed], else from the files the server lists.
  final SpeechModelFeatures features;

  /// More than 0 when the model is on the phone but the server now lists files it lacks (it was fetched before the
  /// voice models were added): the bytes an update fetches. Nothing already there is fetched again.
  final int updateBytes;

  bool get needsUpdate => installed && updateBytes > 0;
}

/// The engine of a build that can download the model: a state, a choice of model, and the download, cancel and remove
/// that go with it. It outlives the screen, so a download carries on when the screen is left.
abstract class SpeechModelController extends SpeechModelEngine
    implements Listenable {
  /// The id of the chosen model: any model the server lists. `whisper-tiny.en-int8` is the default.
  String get chosenId;

  /// Every model the reader can choose, in the server's order; the two English models while the server has not
  /// answered, so a phone that is offline still shows what it has.
  List<SpeechModelOption> get options;

  /// Why the chosen model is not on the phone, or null.
  SpeechModelIssue? get issue;

  /// The server's own words for [SpeechModelIssue.serverFailed] and [SpeechModelIssue.failed].
  String? get issueDetail;

  /// For [SpeechModelIssue.noSpace]: the bytes the download needs free.
  int? get neededBytes;

  /// 0 to 1 while [state] is downloading.
  double get progress;

  /// The download size of the chosen model, in bytes: the server's figure when it has answered, else the planned one.
  int get sizeBytes;

  /// Reads what is on the phone and asks the server what it has. Never throws.
  Future<void> refresh();

  /// Chooses a model. A model already on the phone becomes the one the clip pipeline uses.
  Future<void> choose(String id);

  /// Chooses [id] and fetches only the files it lacks (the voice models, for a model downloaded before they were added).
  Future<void> update(String id);

  /// Starts the download of the chosen model (or checks again when the server could not give it). Returns at once when
  /// one is already running; the work goes on after the screen is left.
  Future<void> download();

  /// Stops the download. What was fetched is kept, so the next one goes on from it.
  void cancel();

  /// Deletes the model files and anything half downloaded.
  Future<void> remove();
}
