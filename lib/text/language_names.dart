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

/// The languages the app names that are written in Latin letters.
const _latin = {
  'de',
  'en',
  'es',
  'fr',
  'it',
  'la',
  'nl',
  'pl',
  'pt',
  'sv',
  'tr',
};

/// Scripts that only one of the languages the app names is written in, as the ranges of their letters.
const _scripts = [
  (0x0370, 0x03FF, 'el'),
  (0x0590, 0x05FF, 'he'),
  (0x0980, 0x09FF, 'bn'),
  (0x0A00, 0x0A7F, 'pa'),
  (0x0A80, 0x0AFF, 'gu'),
  (0x0B80, 0x0BFF, 'ta'),
  (0x0C00, 0x0C7F, 'te'),
  (0x0C80, 0x0CFF, 'kn'),
  (0x0D00, 0x0D7F, 'ml'),
  (0xAC00, 0xD7AF, 'ko'),
];

/// The language to take [word] for, given the language [code] it came with: that of its book or quote, which is English
/// when they name none. A word wholly in another script (পথ) cannot be an English or a French one, so its script says.
/// A script several languages share (Devanagari, Arabic, Cyrillic) says nothing, and [code] stands.
String wordLanguage(String word, String code) {
  final base = code.trim().split(RegExp(r'[-_]')).first.toLowerCase();
  if (base.isNotEmpty && !_latin.contains(base)) return base;
  final letters = [
    for (final m in RegExp(r'\p{L}', unicode: true).allMatches(word))
      m.group(0)!.runes.first,
  ];
  for (final (from, to, language) in _scripts) {
    if (letters.isNotEmpty && letters.every((r) => r >= from && r <= to)) {
      return language;
    }
  }
  return base.isEmpty ? 'en' : base;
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
