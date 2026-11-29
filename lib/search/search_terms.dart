// How the phone reads a search box, in the same way the server does: the loose words must each be found, a quoted
// run is one exact phrase. Pure Dart, no Flutter, so the store, the screens and the tests share it.

/// One part of a query: a loose word (matches inside any word of a field) or a quoted phrase (matches as written).
class SearchTerm {
  const SearchTerm(this.text, {this.phrase = false});

  /// Lower-cased.
  final String text;
  final bool phrase;

  /// The term as the reader would type it.
  String get typed => phrase ? '"$text"' : text;

  @override
  bool operator ==(Object other) =>
      other is SearchTerm && other.text == text && other.phrase == phrase;

  @override
  int get hashCode => Object.hash(text, phrase);

  @override
  String toString() => 'SearchTerm($typed)';
}

final _separators = RegExp(r'[\s,;]+');

/// Splits [query] into terms. A quoted run is one phrase; the rest is split on spaces, commas and semicolons into
/// loose words. A quote that is never closed is dropped and its words are loose, so a stray `"` finds things
/// instead of nothing (the server does the same).
List<SearchTerm> searchTerms(String query) {
  final out = <SearchTerm>[];
  void loose(String s) {
    for (final w in s.split(_separators)) {
      if (w.isNotEmpty) out.add(SearchTerm(w.toLowerCase()));
    }
  }

  if ('"'.allMatches(query).length.isOdd) {
    loose(query.replaceAll('"', ' '));
    return out;
  }
  var rest = query;
  while (true) {
    final i = rest.indexOf('"');
    if (i < 0) {
      loose(rest);
      break;
    }
    final j = rest.indexOf('"', i + 1);
    loose(rest.substring(0, i));
    final p = rest.substring(i + 1, j).trim();
    if (p.isNotEmpty) out.add(SearchTerm(p.toLowerCase(), phrase: true));
    rest = rest.substring(j + 1);
  }
  return out;
}

/// The terms of [query] as one string again, with phrases quoted.
String termsText(List<SearchTerm> terms) => terms.map((t) => t.typed).join(' ');

/// Whether [term] occurs in [text] (ignoring case): inside any word, which includes at the start of one.
bool termIn(String text, SearchTerm term) =>
    term.text.isNotEmpty && text.toLowerCase().contains(term.text);

/// Whether every term occurs in some one of [fields]. A work or a quote matches when each word is found, not
/// necessarily in the same field.
bool allTermsIn(Iterable<String> fields, List<SearchTerm> terms) {
  if (terms.isEmpty) return true;
  final lower = [for (final f in fields) f.toLowerCase()];
  return terms.every((t) => lower.any((f) => f.contains(t.text)));
}

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _isWordChar(int c) => _wordChar.hasMatch(String.fromCharCode(c));

/// How well [term] matches [text]: 0 when it stands as whole word(s), 1 when it starts a word, 2 when it is only
/// inside one, -1 when it is not there.
int matchKind(String text, SearchTerm term) {
  final t = text.toLowerCase();
  final n = term.text;
  if (n.isEmpty) return -1;
  var best = -1;
  var from = 0;
  while (true) {
    final at = t.indexOf(n, from);
    if (at < 0) break;
    final before = at == 0 || !_isWordChar(t.codeUnitAt(at - 1));
    final end = at + n.length;
    final after = end >= t.length || !_isWordChar(t.codeUnitAt(end));
    final kind = before && after
        ? 0
        : before
        ? 1
        : 2;
    if (best < 0 || kind < best) best = kind;
    if (best == 0) break;
    from = at + 1;
  }
  return best;
}

/// A score for ranking, lower is better: for each term, the best of its fields, where a field in [first] counts
/// before a field in [rest] (a title before a publisher) and a whole word before a word start before the inside of
/// a word. Terms add up. Null when some term is in none of the fields.
int? matchScore(
  List<SearchTerm> terms,
  Iterable<String> first,
  Iterable<String> rest,
) {
  var total = 0;
  for (final t in terms) {
    int? best;
    for (final f in first) {
      final k = matchKind(f, t);
      if (k >= 0 && (best == null || k < best)) best = k;
    }
    for (final f in rest) {
      final k = matchKind(f, t);
      if (k >= 0 && (best == null || k + 3 < best)) best = k + 3;
    }
    if (best == null) return null;
    total += best;
  }
  return total;
}
