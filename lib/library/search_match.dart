import 'package:flutter/painting.dart';

import '../search/search_terms.dart';
import 'models.dart';
import 'quote_chips.dart' show creditNames;

final _spaces = RegExp(r'\s+');

/// Where a library search matched, so the list can show why a result is there (README in this folder).
///
/// Two things come from a match. The letters typed are highlighted wherever the result already shows them (a
/// title, a quote's words). When the match sits somewhere the card does not show (an author past the first in a
/// list, a series, a note, a tag), [MatchLine] names only that field and a short piece of it around the match.

/// Which field of a work or a quote a match was found in, when the card does not show that field.
enum MatchField {
  author('app.search_match.author'),
  subtitle('app.search_match.subtitle'),
  series('app.search_match.series'),
  cast('app.search_match.cast'),
  genre('app.search_match.genre'),
  publisher('app.search_match.publisher'),
  isbn('app.search_match.isbn'),
  quote('app.search_match.quote'),
  translation('app.search_match.translation'),
  note('app.search_match.note'),
  speaker('app.search_match.speaker'),
  tag('app.search_match.tag');

  const MatchField(this.labelKey);

  /// The translation key of the field's name.
  final String labelKey;
}

/// The one line shown under a result: the field the match is in, and the part of it around the match.
class MatchLine {
  const MatchLine(this.field, this.snippet);
  final MatchField field;
  final String snippet;

  @override
  bool operator ==(Object other) =>
      other is MatchLine && other.field == field && other.snippet == snippet;

  @override
  int get hashCode => Object.hash(field, snippet);

  @override
  String toString() => 'MatchLine($field, $snippet)';
}

/// Where [query] first occurs in [text], ignoring case, or -1. An empty query occurs nowhere.
int matchIndex(String text, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return -1;
  return text.toLowerCase().indexOf(q);
}

/// A piece of [text] around the first match of [query]: a little before it and a little after, with … where it was
/// cut. A short text comes back whole.
String snippetAround(
  String text,
  String query, {
  int before = 24,
  int after = 36,
  int whole = 60,
}) {
  final clean = text.replaceAll(_spaces, ' ').trim();
  if (clean.length <= whole) return clean;
  final at = matchIndex(clean, query);
  if (at < 0) return '${clean.substring(0, whole).trimRight()}…';
  final q = query.trim().length;
  var from = at - before;
  var to = at + q + after;
  if (from < 0) {
    to -= from;
    from = 0;
  }
  if (to > clean.length) {
    from -= to - clean.length;
    to = clean.length;
    if (from < 0) from = 0;
  }
  return '${from > 0 ? '…' : ''}${clean.substring(from, to).trim()}${to < clean.length ? '…' : ''}';
}

/// [text] as spans with every occurrence of each word of [query] marked by [mark] (ignoring case). With no query,
/// or none in the text, it is one plain span.
List<InlineSpan> highlighted(
  String text,
  String query,
  TextStyle? base,
  TextStyle mark,
) {
  final terms = [for (final t in searchTerms(query)) t.text];
  final lower = text.toLowerCase();
  // Lower-casing can change a text's length (a few letters), which would put the marks in the wrong places.
  if (terms.isEmpty || lower.length != text.length) {
    return [TextSpan(text: text, style: base)];
  }
  final marked = List<bool>.filled(text.length, false);
  var any = false;
  for (final q in terms) {
    var from = 0;
    while (true) {
      final at = lower.indexOf(q, from);
      if (at < 0) break;
      for (var i = at; i < at + q.length; i++) {
        marked[i] = true;
      }
      any = true;
      from = at + 1;
    }
  }
  if (!any) return [TextSpan(text: text, style: base)];
  final spans = <InlineSpan>[];
  var i = 0;
  while (i < text.length) {
    var j = i;
    while (j < text.length && marked[j] == marked[i]) {
      j++;
    }
    spans.add(
      TextSpan(
        text: text.substring(i, j),
        style: marked[i] ? (base ?? const TextStyle()).merge(mark) : base,
      ),
    );
    i = j;
  }
  return spans;
}

/// The first word of [terms] found in [text], or null.
String? _hit(String text, List<SearchTerm> terms) {
  for (final t in terms) {
    if (termIn(text, t)) return t.text;
  }
  return null;
}

bool _any(String text, List<SearchTerm> terms) => _hit(text, terms) != null;

List<String> _workFields(Work w) => [
  w.title,
  w.creator,
  w.details.subtitle,
  w.details.series,
  for (final c in w.details.cast) ...[c.character, c.actor],
  ...w.details.genres,
  w.details.publisher,
  w.details.isbn,
];

/// Whether every word of [query] (and every quoted phrase, as written) is in some field the library search reads
/// on a work: the title, who made it, the subtitle, the series, the cast (character and actor), the genres, the
/// publisher and the ISBN. The words may be in different fields. A blank query matches every work.
bool workMatches(Work w, String query) =>
    allTermsIn(_workFields(w), searchTerms(query));

/// How well a work fits [terms], lower is better, or null when it does not match. A word in the title counts before
/// one only in another field; a whole word before the start of a word before the inside of one.
int? workScore(Work w, List<SearchTerm> terms) =>
    matchScore(terms, [w.title], _workFields(w).skip(1));

/// How well a quote fits [terms], lower is better, or null when it does not match. Its words and translation count
/// before its note, speaker, tags and the title and maker of its work.
int? quoteScore(Quote q, Work? work, List<SearchTerm> terms) => matchScore(
  terms,
  [q.text, q.translation],
  [q.note, q.speaker, ...q.tags, work?.title ?? '', work?.creator ?? ''],
);

/// The line to show under a work, or null when the card already shows the match: in the title, or in the first
/// name of the credit. A match in a later name of a long credit, or in a field the card does not draw, is named.
MatchLine? hiddenWorkMatch(Work w, String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return null;
  if (_any(w.title, terms)) return null;
  if (_any(w.creator, terms)) {
    final names = creditNames(w.creator);
    final i = names.indexWhere((n) => _any(n, terms));
    if (i <= 0) return null;
    return MatchLine(
      MatchField.author,
      snippetAround(names[i], _hit(names[i], terms)!),
    );
  }
  String? snippet(String text) {
    final h = _hit(text, terms);
    return h == null ? null : snippetAround(text, h);
  }

  final subtitle = snippet(w.details.subtitle);
  if (subtitle != null) return MatchLine(MatchField.subtitle, subtitle);
  final series = snippet(w.details.series);
  if (series != null) return MatchLine(MatchField.series, series);
  for (final c in w.details.cast) {
    for (final name in [c.actor, c.character]) {
      final s = snippet(name);
      if (s != null) return MatchLine(MatchField.cast, s);
    }
  }
  for (final g in w.details.genres) {
    if (_any(g, terms)) return MatchLine(MatchField.genre, g);
  }
  final publisher = snippet(w.details.publisher);
  if (publisher != null) return MatchLine(MatchField.publisher, publisher);
  if (_any(w.details.isbn, terms)) {
    return MatchLine(MatchField.isbn, w.details.isbn);
  }
  return null;
}

/// How far into a quote's words a match can sit and still be on a card that shows five lines of them.
const _visibleWordsReach = 160;

/// The line to show under a quote card, or null when the card already shows the match: in the first part of its
/// words, in the title or the maker of its work (the card's header). A match in the rest of a long quote, the
/// translation, the note, who said it or a tag is named.
MatchLine? hiddenQuoteMatch(Quote q, Work? work, String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return null;
  final inText = [
    for (final t in terms)
      if (termIn(q.text, t)) matchIndex(q.text, t.text),
  ];
  if (inText.isNotEmpty) {
    final at = inText.reduce((a, b) => a < b ? a : b);
    return at < _visibleWordsReach
        ? null
        : MatchLine(
            MatchField.quote,
            snippetAround(q.text, _hit(q.text, terms)!),
          );
  }
  if (work != null && (_any(work.title, terms) || _any(work.creator, terms))) {
    return null;
  }
  String? snippet(String text) {
    final h = _hit(text, terms);
    return h == null ? null : snippetAround(text, h);
  }

  final translation = snippet(q.translation);
  if (translation != null) {
    return MatchLine(MatchField.translation, translation);
  }
  final note = snippet(q.note);
  if (note != null) return MatchLine(MatchField.note, note);
  final speaker = snippet(q.speaker);
  if (speaker != null) return MatchLine(MatchField.speaker, speaker);
  for (final t in q.tags) {
    if (_any(t, terms)) return MatchLine(MatchField.tag, '#$t');
  }
  return null;
}
