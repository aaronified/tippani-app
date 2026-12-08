import '../library/models.dart';
import 'search_terms.dart';

/// Typo correction for the phone's search, ported from the server's internal/search (correct.go, levenshtein.go) so
/// both forgive the same slips. Pure Dart.
///
/// A word is left alone when it is under 3 letters, or is a word of the library or the start of one (or sits inside
/// one, which the phone also matches). Otherwise it becomes the nearest library word within 1 edit (3 to 5 letters)
/// or 2 edits (longer); a tie goes to the lowest distance, then the word in most documents, then alphabetical order.
/// The last word may be a typo in a word still being typed, so it is measured against the start of each library word.

/// The words of the library and how many works or quotes each is in.
class SearchVocabularyIndex {
  SearchVocabularyIndex(this.docFrequency);

  /// Lower-cased word -> number of documents (a work, a quote) it is in.
  final Map<String, int> docFrequency;

  /// The words of what is on the phone: for a work its title, creator, subtitle, series, cast, genres and publisher;
  /// for a quote its text, translation, note, speaker and tags.
  factory SearchVocabularyIndex.fromLibrary(
    Iterable<Work> works,
    Iterable<Quote> quotes,
  ) {
    final df = <String, int>{};
    void doc(Iterable<String> fields) {
      final seen = <String>{};
      for (final f in fields) {
        for (final m in _word.allMatches(f.toLowerCase())) {
          seen.add(m.group(0)!);
        }
      }
      for (final w in seen) {
        df[w] = (df[w] ?? 0) + 1;
      }
    }

    for (final w in works) {
      doc([
        w.title,
        w.creator,
        w.details.subtitle,
        w.details.series,
        for (final c in w.details.cast) ...[c.character, c.actor],
        ...w.details.genres,
        w.details.publisher,
      ]);
    }
    for (final q in quotes) {
      doc([q.text, q.translation, q.note, q.speaker, ...q.tags]);
    }
    return SearchVocabularyIndex(df);
  }

  /// [terms] with each correctable loose word replaced by its nearest library word. Null when nothing changed.
  /// A phrase is never touched.
  List<SearchTerm>? correct(List<SearchTerm> terms) {
    final out = [...terms];
    var changed = false;
    for (var i = 0; i < terms.length; i++) {
      final t = terms[i];
      if (t.phrase) continue;
      final runes = t.text.runes.toList();
      final budget = editBudget(runes.length);
      if (budget == 0) continue;
      if (_isLive(t.text)) continue;
      final last = i == terms.length - 1;
      final best = _nearest(runes, budget, last);
      if (best != null && best != t.text) {
        out[i] = SearchTerm(best);
        changed = true;
      }
    }
    return changed ? out : null;
  }

  /// A library word, the start of one, or inside one.
  bool _isLive(String w) => docFrequency.keys.any((v) => v.contains(w));

  String? _nearest(List<int> runes, int budget, bool prefix) {
    var bestDist = budget + 1;
    var bestDoc = 0;
    String? best;
    docFrequency.forEach((term, doc) {
      final d = editDistance(runes, term.runes.toList(), budget, prefix);
      if (d > budget) return;
      if (d < bestDist ||
          (d == bestDist && doc > bestDoc) ||
          (d == bestDist &&
              doc == bestDoc &&
              best != null &&
              term.compareTo(best!) < 0)) {
        bestDist = d;
        bestDoc = doc;
        best = term;
      }
    });
    return best;
  }
}

final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// The words of [text] as the vocabulary holds them: lower-cased runs of letters and digits.
Iterable<String> vocabularyWords(String text) =>
    _word.allMatches(text.toLowerCase()).map((m) => m.group(0)!);

/// How many edits a word of [n] letters may be from a library word: none under 3 letters, 1 up to 5, else 2.
int editBudget(int n) => n < 3
    ? 0
    : n <= 5
    ? 1
    : 2;

/// The edit distance between [a] and [b], or [budget] + 1 once it is certainly more than [budget]. With [prefix]
/// it is the distance to the closest start of [b] instead, for a word still being typed.
int editDistance(List<int> a, List<int> b, int budget, bool prefix) {
  final la = a.length, lb = b.length;
  if (!prefix) {
    final d = la - lb;
    if (d > budget || -d > budget) return budget + 1;
  }
  var prev = List<int>.generate(lb + 1, (j) => j);
  var curr = List<int>.filled(lb + 1, 0);
  for (var i = 1; i <= la; i++) {
    curr[0] = i;
    var rowMin = curr[0];
    for (var j = 1; j <= lb; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var m = prev[j] + 1;
      if (curr[j - 1] + 1 < m) m = curr[j - 1] + 1;
      if (prev[j - 1] + cost < m) m = prev[j - 1] + cost;
      curr[j] = m;
      if (m < rowMin) rowMin = m;
    }
    if (rowMin > budget) return budget + 1;
    final t = prev;
    prev = curr;
    curr = t;
  }
  if (prefix) {
    var best = prev[0];
    for (var j = 1; j <= lb; j++) {
      if (prev[j] < best) best = prev[j];
    }
    return best;
  }
  return prev[lb];
}
