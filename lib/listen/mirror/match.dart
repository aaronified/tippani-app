/// How a book from a source is matched to a work the phone already has. Pure, so every rule is tested.
library;

const _articles = ['the ', 'a ', 'an '];

/// A title or a name made comparable: lower case, accents folded, punctuation gone, a leading article dropped,
/// spaces collapsed.
String normalise(String text) {
  var t = text.toLowerCase();
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final r in t.runes) {
    final c = String.fromCharCode(r);
    final i = from.indexOf(c);
    b.write(i >= 0 ? to[i] : c);
  }
  t = b.toString().replaceAll(RegExp(r'[^a-z0-9ঀ-৿ ]+'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final a in _articles) {
    if (t.startsWith(a)) {
      t = t.substring(a.length);
      break;
    }
  }
  return t;
}

/// The first author of a list as a source writes it (`A, B`, `A & B`, `A and B`), normalised, with the words
/// sorted so `Harari Yuval` and `Yuval Harari` agree.
String firstCreator(String names) {
  final first = names
      .split(RegExp(r'\s*(?:,|;|&|\band\b)\s*', caseSensitive: false))
      .firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
  final words = normalise(first).split(' ').where((w) => w.isNotEmpty).toList()
    ..sort();
  return words.join(' ');
}

enum MatchStrength {
  /// Same title and same first author: link without asking.
  strong,

  /// Same title, and one side has no author to compare: probably the same, not certain.
  weak,

  none,
}

MatchStrength matchOf({
  required String title,
  required String creator,
  required String otherTitle,
  required String otherCreator,
}) {
  if (normalise(title).isEmpty || normalise(title) != normalise(otherTitle)) {
    return MatchStrength.none;
  }
  final a = firstCreator(creator);
  final b = firstCreator(otherCreator);
  if (a.isEmpty || b.isEmpty) return MatchStrength.weak;
  return a == b ? MatchStrength.strong : MatchStrength.none;
}
