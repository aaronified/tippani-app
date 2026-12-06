/// Asking the Tippani server to translate a quote (ADR-0068, server ADR-0948).
///
/// The server runs its engine only while this call is being answered, and keeps the answer, so asking twice for the
/// same words is free. The call is never made on its own: a reader presses Translate.
library;

import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../api/capabilities.dart';

/// The server feature that says an engine is installed and an admin has switched it on.
const String translateFeature = 'translate';

/// Why a translation did not arrive, in the cases a reader can act on.
enum TranslateFailure { notOffered, busy, pairUnavailable, tooLong, other }

class TranslateException implements Exception {
  const TranslateException(this.failure);
  final TranslateFailure failure;
}

/// The engine's language codes, from what a reader typed into a quote's language field (a code, or the name).
String? languageCode(String typed) {
  final t = typed.trim().toLowerCase();
  final code = RegExp(r'^([a-z]{2,3})([-_][a-z0-9]+)?$').firstMatch(t);
  if (code != null) return code.group(1);
  const names = <String, String>{
    'english': 'en',
    'bengali': 'bn',
    'bangla': 'bn',
    'hindi': 'hi',
    'urdu': 'ur',
    'french': 'fr',
    'german': 'de',
    'spanish': 'es',
    'portuguese': 'pt',
    'italian': 'it',
    'russian': 'ru',
    'arabic': 'ar',
    'chinese': 'zh',
    'japanese': 'ja',
    'korean': 'ko',
    'dutch': 'nl',
    'turkish': 'tr',
    'persian': 'fa',
    'tamil': 'ta',
    'telugu': 'te',
    'greek': 'el',
    'polish': 'pl',
    'swedish': 'sv',
  };
  final base = t.split(RegExp(r'[-_ (]')).first;
  return names[t] ?? names[base];
}

/// The language to translate into: the reader's own, or English when the quote is already in it.
String targetLanguage(String from, String readerLanguage) =>
    from == readerLanguage ? 'en' : readerLanguage;

class TranslateService {
  const TranslateService({required this.offered, required this.ask});

  /// Whether the paired server advertises translation right now.
  final bool Function() offered;

  final Future<String> Function(String text, String from, String to) ask;

  /// The service the app runs: the paired phone's own client, and the capabilities the server last gave.
  factory TranslateService.forServer({
    required bool Function() paired,
    required Capabilities? Function() capabilities,
    required Future<T?> Function<T>(Future<T> Function(ApiClient c) run)
    withClient,
  }) => TranslateService(
    offered: () => paired() && (capabilities()?.has(translateFeature) ?? false),
    ask: (text, from, to) async {
      try {
        final r = await withClient(
          (c) =>
              c.postJson('/translate', {'text': text, 'from': from, 'to': to}),
        );
        final out = r is Map ? r['text'] : null;
        if (out is! String || out.trim().isEmpty) {
          throw const TranslateException(TranslateFailure.other);
        }
        return out;
      } on ApiException catch (e) {
        throw TranslateException(switch (e.status) {
          404 => TranslateFailure.notOffered,
          429 => TranslateFailure.busy,
          422 => TranslateFailure.pairUnavailable,
          413 => TranslateFailure.tooLong,
          _ => TranslateFailure.other,
        });
      }
    },
  );

  Future<String> translate(String text, String from, String to) =>
      ask(text, from, to);
}

/// Gives the quote popup the [TranslateService] without every screen taking one.
class TranslateScope extends InheritedWidget {
  const TranslateScope({
    super.key,
    required this.service,
    required super.child,
  });

  final TranslateService? service;

  static TranslateService? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TranslateScope>()?.service;

  @override
  bool updateShouldNotify(TranslateScope old) => old.service != service;
}
