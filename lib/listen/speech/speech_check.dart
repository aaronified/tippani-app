import 'dart:convert';

/// The three ways a bookmark clip can be given words, as the Speech check screen lists them.
enum SpeechRoute { own, phone, online }

/// What one test of a route found, kept so the screen shows the last real result when it is opened again.
class SpeechCheckResult {
  const SpeechCheckResult({
    required this.ok,
    required this.at,
    this.text,
    this.error,
    this.seconds,
    this.sentences,
    this.loadSeconds,
    this.peakMb,
  });

  /// True when the route put words to the sample.
  final bool ok;
  final DateTime at;

  /// The words heard (only when [ok]).
  final String? text;

  /// A short code for what went wrong (`no_speech`, `language`, ...), never audio or words.
  final String? error;

  /// How long the test took, and (for Tippani's own model) how many sentences came back with times.
  final double? seconds;
  final int? sentences;

  /// For Tippani's own model: how long loading it took, and the most memory the app used (megabytes).
  final double? loadSeconds;
  final int? peakMb;

  String toJson() => jsonEncode({
    'ok': ok,
    'at': at.millisecondsSinceEpoch,
    'text': text,
    'error': error,
    'seconds': seconds,
    'sentences': sentences,
    'load_seconds': loadSeconds,
    'peak_mb': peakMb,
  });

  /// Null for text that is not a result this class wrote.
  static SpeechCheckResult? fromJson(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final ok = j['ok'];
      final at = j['at'];
      if (ok is! bool || at is! int) return null;
      return SpeechCheckResult(
        ok: ok,
        at: DateTime.fromMillisecondsSinceEpoch(at),
        text: j['text'] as String?,
        error: j['error'] as String?,
        seconds: (j['seconds'] as num?)?.toDouble(),
        sentences: j['sentences'] as int?,
        loadSeconds: (j['load_seconds'] as num?)?.toDouble(),
        peakMb: j['peak_mb'] as int?,
      );
    } on Object {
      return null;
    }
  }
}

/// What the phone says about its speech service, from the native `speechStatus` call.
class PhoneSpeechStatus {
  const PhoneSpeechStatus({
    required this.availability,
    required this.language,
    this.service,
    this.modelInstalled,
  });

  /// Nothing known: the native side did not answer.
  static const unknown = PhoneSpeechStatus(
    availability: 'none',
    language: 'en-US',
  );

  /// `ondevice`, `online_only` or `none`.
  final String availability;

  /// The tag asked about (`en-US`).
  final String language;

  /// The speech service's name, when the phone gives it.
  final String? service;

  /// Whether the on-device model for [language] is installed; null when the phone cannot say.
  final bool? modelInstalled;

  static PhoneSpeechStatus fromMap(Object? raw) {
    if (raw is! Map) return unknown;
    return PhoneSpeechStatus(
      availability: raw['availability'] is String
          ? raw['availability'] as String
          : 'none',
      language: raw['language'] is String ? raw['language'] as String : 'en-US',
      service: raw['service'] is String ? raw['service'] as String : null,
      modelInstalled: raw['modelInstalled'] is bool
          ? raw['modelInstalled'] as bool
          : null,
    );
  }
}

/// What the native `speechTest` call answered: the words, or a short code, and the seconds it took.
class SpeechTestOutcome {
  const SpeechTestOutcome({this.text, this.error, this.seconds = 0});

  final String? text;
  final String? error;
  final double seconds;

  bool get ok => text != null && text!.trim().isNotEmpty;

  static SpeechTestOutcome fromMap(Object? raw) {
    if (raw is! Map) return const SpeechTestOutcome(error: 'unsupported');
    final text = raw['text'] is String ? raw['text'] as String : null;
    final heard = text != null && text.trim().isNotEmpty;
    return SpeechTestOutcome(
      text: heard ? text : null,
      error: heard
          ? null
          : (raw['error'] is String ? raw['error'] as String : 'no_speech'),
      seconds: (raw['seconds'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// The route the app will try first for a clip, from the last real test of each: Tippani's own model, then the phone's
/// own service on the phone, then online, which counts only while online speech is allowed. A route counts when its last
/// test found words. Null when none does.
SpeechRoute? speechWillUse({
  required Map<SpeechRoute, SpeechCheckResult?> results,
  required bool ownReady,
  required bool allowOnline,
}) {
  if (ownReady && (results[SpeechRoute.own]?.ok ?? false)) {
    return SpeechRoute.own;
  }
  if (results[SpeechRoute.phone]?.ok ?? false) return SpeechRoute.phone;
  if (allowOnline && (results[SpeechRoute.online]?.ok ?? false)) {
    return SpeechRoute.online;
  }
  return null;
}

/// The name of the language a tag is for, in English, for the screen's words; the tag itself when it is not known.
String speechLanguageName(String tag) {
  const names = {
    'en': 'English',
    'bn': 'Bengali',
    'hi': 'Hindi',
    'de': 'German',
    'fr': 'French',
    'es': 'Spanish',
    'it': 'Italian',
    'pt': 'Portuguese',
    'nl': 'Dutch',
    'ru': 'Russian',
    'ja': 'Japanese',
    'zh': 'Chinese',
    'ko': 'Korean',
    'ar': 'Arabic',
    'tr': 'Turkish',
    'pl': 'Polish',
    'sv': 'Swedish',
  };
  return names[tag.split('-').first.toLowerCase()] ?? tag;
}
