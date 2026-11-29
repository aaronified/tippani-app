import 'package:flutter/painting.dart';

import 'models.dart';
import 'quote_chips.dart' show creditNames;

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
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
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

/// [text] as spans with every occurrence of [query] marked by [mark] (ignoring case). With no query, or none in
/// the text, it is one plain span.
List<InlineSpan> highlighted(
  String text,
  String query,
  TextStyle? base,
  TextStyle mark,
) {
  final q = query.trim().toLowerCase();
  final lower = text.toLowerCase();
  // Lower-casing can change a text's length (a few letters), which would put the marks in the wrong places.
  if (q.isEmpty || lower.length != text.length || !lower.contains(q)) {
    return [TextSpan(text: text, style: base)];
  }
  final spans = <InlineSpan>[];
  var from = 0;
  while (true) {
    final at = lower.indexOf(q, from);
    if (at < 0) break;
    if (at > from) {
      spans.add(TextSpan(text: text.substring(from, at), style: base));
    }
    spans.add(
      TextSpan(
        text: text.substring(at, at + q.length),
        style: (base ?? const TextStyle()).merge(mark),
      ),
    );
    from = at + q.length;
  }
  if (from < text.length) {
    spans.add(TextSpan(text: text.substring(from), style: base));
  }
  return spans;
}

bool _has(String text, String query) => matchIndex(text, query) >= 0;

/// Whether [query] is in any field the library search reads on a work: the title, who made it, the subtitle, the
/// series, the cast (character and actor), the genres, the publisher and the ISBN.
bool workMatches(Work w, String query) =>
    _has(w.title, query) ||
    _has(w.creator, query) ||
    _has(w.details.subtitle, query) ||
    _has(w.details.series, query) ||
    w.details.cast.any(
      (c) => _has(c.character, query) || _has(c.actor, query),
    ) ||
    w.details.genres.any((g) => _has(g, query)) ||
    _has(w.details.publisher, query) ||
    _has(w.details.isbn, query);

/// The line to show under a work, or null when the card already shows the match: in the title, or in the first
/// name of the credit. A match in a later name of a long credit, or in a field the card does not draw, is named.
MatchLine? hiddenWorkMatch(Work w, String query) {
  if (query.trim().isEmpty) return null;
  if (_has(w.title, query)) return null;
  if (_has(w.creator, query)) {
    final names = creditNames(w.creator);
    final i = names.indexWhere((n) => _has(n, query));
    if (i <= 0) return null;
    return MatchLine(MatchField.author, snippetAround(names[i], query));
  }
  if (_has(w.details.subtitle, query)) {
    return MatchLine(
      MatchField.subtitle,
      snippetAround(w.details.subtitle, query),
    );
  }
  if (_has(w.details.series, query)) {
    return MatchLine(MatchField.series, snippetAround(w.details.series, query));
  }
  for (final c in w.details.cast) {
    for (final name in [c.actor, c.character]) {
      if (_has(name, query)) {
        return MatchLine(MatchField.cast, snippetAround(name, query));
      }
    }
  }
  for (final g in w.details.genres) {
    if (_has(g, query)) return MatchLine(MatchField.genre, g);
  }
  if (_has(w.details.publisher, query)) {
    return MatchLine(
      MatchField.publisher,
      snippetAround(w.details.publisher, query),
    );
  }
  if (_has(w.details.isbn, query)) {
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
  if (query.trim().isEmpty) return null;
  final at = matchIndex(q.text, query);
  if (at >= 0) {
    return at < _visibleWordsReach
        ? null
        : MatchLine(MatchField.quote, snippetAround(q.text, query));
  }
  if (work != null && (_has(work.title, query) || _has(work.creator, query))) {
    return null;
  }
  if (_has(q.translation, query)) {
    return MatchLine(
      MatchField.translation,
      snippetAround(q.translation, query),
    );
  }
  if (_has(q.note, query)) {
    return MatchLine(MatchField.note, snippetAround(q.note, query));
  }
  if (_has(q.speaker, query)) {
    return MatchLine(MatchField.speaker, snippetAround(q.speaker, query));
  }
  for (final t in q.tags) {
    if (_has(t, query)) return MatchLine(MatchField.tag, '#$t');
  }
  return null;
}
