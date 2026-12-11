/// One dictionary entry as the packs and the saved words keep it (the fluenough pack format 1, Tippani ADR-0094).
library;

class DictExample {
  const DictExample(this.text, [this.translation = '']);

  final String text;
  final String translation;

  static DictExample? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'] ?? j['text'];
    if (t is! String || t.isEmpty) return null;
    final tr = j['tr'];
    return DictExample(t, tr is String ? tr : '');
  }

  Map<String, Object?> toJson() => {
    't': text,
    if (translation.isNotEmpty) 'tr': translation,
  };
}

class DictSense {
  const DictSense(
    this.gloss, {
    this.tags = const [],
    this.examples = const [],
    this.synonyms = const [],
  });

  final String gloss;
  final List<String> tags;
  final List<DictExample> examples;
  final List<String> synonyms;

  static DictSense? fromJson(Object? j) {
    if (j is! Map) return null;
    final g = j['g'];
    if (g is! String || g.isEmpty) return null;
    List<String> strings(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is String && e.isNotEmpty) e,
    ];
    return DictSense(
      g,
      tags: strings(j['t']),
      synonyms: strings(j['syn']),
      examples: [
        if (j['ex'] is List)
          for (final e in j['ex'] as List)
            if (DictExample.fromJson(e) != null) DictExample.fromJson(e)!,
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'g': gloss,
    if (tags.isNotEmpty) 't': tags,
    if (examples.isNotEmpty) 'ex': [for (final e in examples) e.toJson()],
    if (synonyms.isNotEmpty) 'syn': synonyms,
  };
}

class DictEntry {
  const DictEntry({
    required this.headword,
    required this.partOfSpeech,
    required this.language,
    this.ipa = '',
    this.gender = '',
    this.senses = const [],
    this.etymology = '',
    this.source = '',
    this.pageUrl = '',
  });

  final String headword;

  /// `noun`, `verb`, `adj` and so on, as the pack writes it.
  final String partOfSpeech;

  /// The language code the entry is in (`en`, `de`).
  final String language;
  final String ipa;
  final String gender;
  final List<DictSense> senses;
  final String etymology;

  /// Where it came from: `pack` for a downloaded or bundled pack, `wiktionary` for a live lookup.
  final String source;

  /// The Wiktionary page of the word, for the credit line.
  final String pageUrl;

  /// The first sense, for a list.
  String get firstMeaning => senses.isEmpty ? '' : senses.first.gloss;

  static DictEntry? fromPack(
    Object? j,
    String language, {
    String pageUrl = '',
  }) {
    if (j is! Map) return null;
    final h = j['h'];
    if (h is! String || h.isEmpty) return null;
    final senses = [
      if (j['s'] is List)
        for (final s in j['s'] as List)
          if (DictSense.fromJson(s) != null) DictSense.fromJson(s)!,
    ];
    return DictEntry(
      headword: h,
      partOfSpeech: j['p'] is String ? j['p'] as String : '',
      language: language,
      ipa: j['ipa'] is String ? j['ipa'] as String : '',
      gender: j['g'] is String ? j['g'] as String : '',
      senses: senses,
      etymology: j['ety'] is String ? j['ety'] as String : '',
      source: 'pack',
      pageUrl: pageUrl.replaceAll('{title}', Uri.encodeComponent(h)),
    );
  }

  /// The copy a saved word keeps (and the server stores as text).
  Map<String, Object?> toJson() => {
    'h': headword,
    'p': partOfSpeech,
    'l': language,
    if (ipa.isNotEmpty) 'ipa': ipa,
    if (gender.isNotEmpty) 'g': gender,
    's': [for (final s in senses) s.toJson()],
    if (etymology.isNotEmpty) 'ety': etymology,
    'src': source,
    if (pageUrl.isNotEmpty) 'url': pageUrl,
  };

  static DictEntry? fromJson(Object? j) {
    final e = fromPack(
      j,
      (j is Map && j['l'] is String) ? j['l'] as String : '',
    );
    if (e == null || j is! Map) return e;
    return DictEntry(
      headword: e.headword,
      partOfSpeech: e.partOfSpeech,
      language: e.language,
      ipa: e.ipa,
      gender: e.gender,
      senses: e.senses,
      etymology: e.etymology,
      source: j['src'] is String ? j['src'] as String : '',
      pageUrl: j['url'] is String ? j['url'] as String : '',
    );
  }
}
