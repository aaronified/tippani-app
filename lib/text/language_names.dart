import '../l10n/english.g.dart';
import '../l10n/l10n.dart';

/// The languages the app has a name for, by ISO 639-1 code.
const _named = {
  'ar',
  'bn',
  'de',
  'el',
  'en',
  'es',
  'fa',
  'fr',
  'gu',
  'he',
  'hi',
  'it',
  'ja',
  'kn',
  'ko',
  'la',
  'ml',
  'mr',
  'nl',
  'pa',
  'pl',
  'pt',
  'ru',
  'sa',
  'sv',
  'ta',
  'te',
  'tr',
  'uk',
  'ur',
  'zh',
};

/// A language as a person names it ("Bengali", in the app's language) for a code the server or the reader stored
/// ("bn", "bn-IN", "BN"). A code the app has no name for, or a name already written out ("Bengali"), comes back as it
/// was given: the reader's own words are never replaced by a guess.
String languageName(String code) {
  final s = code.trim();
  final base = s.split(RegExp(r'[-_]')).first.toLowerCase();
  if (s.length > 8 || !_named.contains(base)) return s;
  return tx('app.lang.$base');
}

/// What to keep for what a language box holds, the other way about from [languageName]. [was] is what the box was
/// filled from: left as it was shown, it goes back exactly as stored ("bn-IN" stays "bn-IN"). A name the app knows, in
/// the app's language or in English, is kept as its code; anything else as typed.
String languageStored(String typed, {String was = ''}) {
  final s = typed.trim();
  if (s == languageName(was)) return was.trim();
  final low = s.toLowerCase();
  for (final c in _named) {
    final token = 'app.lang.$c';
    if (tx(token).toLowerCase() == low ||
        englishTokens[token]!.toLowerCase() == low) {
      return c;
    }
  }
  return s;
}

/// The parts of speech the app has a word for, by the short tag a dictionary gives them.
const _parts = {
  'adj',
  'adv',
  'conj',
  'det',
  'intj',
  'noun',
  'num',
  'particle',
  'phrase',
  'prefix',
  'prep',
  'pron',
  'propn',
  'suffix',
  'verb',
};

/// A part of speech in words ("proper noun") for a dictionary's tag ("propn"); an unknown tag as it came.
String partOfSpeechName(String tag) {
  final t = tag.trim().toLowerCase();
  return _parts.contains(t) ? tx('app.dictionary.pos.$t') : tag;
}
