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
