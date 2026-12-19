import 'models.dart';

/// Compares two strings the way a reader counts: case does not matter and a run of digits is a number, so
/// "p. 8" comes before "p. 10" and "Chapter 2" before "Chapter 10".
int naturalCompare(String a, String b) =>
    _compareParts(_naturalParts(a), _naturalParts(b));

/// [s] as [naturalCompare] compares it, worked out once: a list of thousands of titles is cut once per title and
/// sorted with [compareNaturalKeys], rather than cut twice in every comparison.
NaturalKey naturalKey(String s) => _naturalParts(s);

/// Two [naturalKey]s in the order [naturalCompare] puts their strings in.
int compareNaturalKeys(NaturalKey a, NaturalKey b) => _compareParts(a, b);

/// A string cut into its runs of digits and of everything else (see [naturalKey]).
typedef NaturalKey = List<(String, int?)>;

final _digitRuns = RegExp(r'\d+|\D+');

/// [s] cut into its runs of digits and of everything else, each with its number when it is one: what
/// [naturalCompare] compares, worked out once per string rather than once per comparison when a list is sorted.
List<(String, int?)> _naturalParts(String s) => [
  for (final m in _digitRuns.allMatches(s.toLowerCase()))
    (m.group(0)!, int.tryParse(m.group(0)!)),
];

int _compareParts(List<(String, int?)> x, List<(String, int?)> y) {
  for (var i = 0; i < x.length && i < y.length; i++) {
    final (p, pn) = x[i];
    final (q, qn) = y[i];
    final c = pn != null && qn != null ? pn.compareTo(qn) : p.compareTo(q);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

/// [quotes] as they read in the work: by chapter (a quote with no chapter last), then by where in the chapter,
/// then by when the reader met it. Each quote's chapter and place are cut into their parts once, so a work of five
/// thousand quotes sorts in milliseconds rather than splitting two strings for every one of sixty thousand
/// comparisons.
List<Quote> readingOrder(List<Quote> quotes) {
  final keyed = [
    for (final q in quotes)
      (
        q: q,
        empty: q.chapter.trim().isEmpty,
        chapter: _naturalParts(q.chapter.trim()),
        place: _naturalParts(q.location),
      ),
  ];
  keyed.sort((a, b) {
    if (a.empty != b.empty) return a.empty ? 1 : -1;
    var c = _compareParts(a.chapter, b.chapter);
    if (c != 0) return c;
    c = _compareParts(a.place, b.place);
    if (c != 0) return c;
    c = a.q.notedAt.compareTo(b.q.notedAt);
    return c != 0 ? c : a.q.id.compareTo(b.q.id);
  });
  return [for (final k in keyed) k.q];
}

/// A chapter and its quotes. [name] is empty for the quotes that have none.
class ChapterGroup {
  const ChapterGroup(this.name, this.quotes);
  final String name;
  final List<Quote> quotes;
}

/// [quotes], already in [readingOrder], cut into their chapters.
List<ChapterGroup> groupByChapter(List<Quote> quotes) {
  final groups = <ChapterGroup>[];
  for (final q in quotes) {
    final name = q.chapter.trim();
    if (groups.isEmpty || groups.last.name != name) {
      groups.add(ChapterGroup(name, [q]));
    } else {
      groups.last.quotes.add(q);
    }
  }
  return groups;
}

/// How the quotes of a work are ordered.
enum QuoteOrder {
  reading('app.work.in_reading_order'),
  newest('app.board.newest_first'),
  oldest('app.board.oldest_first');

  const QuoteOrder(this.label);
  final String label;
}

/// What the quotes of a work are gathered under.
enum QuoteGroup {
  chapter('board.sort.chapter.label'),
  colour('common.field.colour.label'),
  tag('common.field.tag.label'),
  speaker('anthologies.form.fields.credit.label'),
  month('app.work_order.month_noted'),
  none('app.works_view.no_grouping');

  const QuoteGroup(this.label);
  final String label;
}

/// [quotes] in the order asked for. Never changes the list it is given.
List<Quote> orderQuotes(List<Quote> quotes, QuoteOrder order) {
  switch (order) {
    case QuoteOrder.reading:
      return readingOrder(quotes);
    case QuoteOrder.newest:
      return [...quotes]..sort((a, b) {
        final c = b.notedAt.compareTo(a.notedAt);
        return c != 0 ? c : b.id.compareTo(a.id);
      });
    case QuoteOrder.oldest:
      return [...quotes]..sort((a, b) {
        final c = a.notedAt.compareTo(b.notedAt);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
  }
}

/// A heading's key (empty: "none of these") and its quotes.
class QuoteSection {
  const QuoteSection(this.key, this.quotes);
  final String key;
  final List<Quote> quotes;
}

const _colourOrder = ['yellow', 'blue', 'pink', 'orange', 'green', 'purple'];

String _two(int n) => n.toString().padLeft(2, '0');

/// [ordered] cut into sections by [group], each keeping the order [ordered] has. A quote with several tags (or
/// several speakers) is in the section of each. Keys are not words: the screen says what each one is called.
/// For [QuoteGroup.chapter] the sections follow [ordered] (so reading order reads as a book); the others are
/// ordered by their key, the untagged and unnamed last, the months newest first.
List<QuoteSection> sectionQuotes(List<Quote> ordered, QuoteGroup group) {
  if (group == QuoteGroup.none) return [QuoteSection('', ordered)];
  final by = <String, List<Quote>>{};
  void put(String k, Quote q) => by.putIfAbsent(k, () => []).add(q);
  for (final q in ordered) {
    switch (group) {
      case QuoteGroup.chapter:
        put(q.chapter.trim(), q);
      case QuoteGroup.colour:
        put(q.color.isEmpty ? 'yellow' : q.color, q);
      case QuoteGroup.tag:
        if (q.tags.isEmpty) {
          put('', q);
        } else {
          for (final t in q.tags) {
            put(t, q);
          }
        }
      case QuoteGroup.speaker:
        final names = speakerNamesOf(q.speaker);
        if (names.isEmpty) {
          put('', q);
        } else {
          for (final n in names) {
            put(n, q);
          }
        }
      case QuoteGroup.month:
        final d = q.notedAt.toLocal();
        put('${d.year}-${_two(d.month)}', q);
      case QuoteGroup.none:
        break;
    }
  }
  final keys = by.keys.toList();
  int lastIfEmpty(String a, String b) {
    if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
    return 0;
  }

  switch (group) {
    case QuoteGroup.chapter:
      // first appearance; a chapter-less run is last when the order is reading order
      break;
    case QuoteGroup.colour:
      keys.sort((a, b) {
        final i = _colourOrder.indexOf(a), j = _colourOrder.indexOf(b);
        return (i < 0 ? 99 : i).compareTo(j < 0 ? 99 : j);
      });
    case QuoteGroup.month:
      keys.sort((a, b) => b.compareTo(a));
    default:
      keys.sort((a, b) {
        final c = lastIfEmpty(a, b);
        return c != 0 ? c : naturalCompare(a, b);
      });
  }
  return [for (final k in keys) QuoteSection(k, by[k]!)];
}

/// The names in a "who said it" field, each once, in the order typed.
List<String> speakerNamesOf(String speaker) {
  final seen = <String>{};
  return [
    for (final n in speaker.split(RegExp(r'\s*(?:,|;|/|&|\band\b)\s*')))
      if (n.trim().isNotEmpty && seen.add(n.trim().toLowerCase())) n.trim(),
  ];
}
