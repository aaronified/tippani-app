/// Choosing the part of a bookmark clip that becomes the quote, and what that choice means for the chapter and the
/// time the quote is filed under (ADR-0049, ADR-0055). Everything here is pure, so each rule has a test.
///
/// Times are seconds in the whole book. A sentence's own times are seconds from the start of the clip, as the native
/// side keeps them, and are turned into book time with the clip's start.
library;

import '../player/bookmark_clip.dart';

/// One chapter of the book. [index] counts from 0.
class BookChapter {
  const BookChapter({
    required this.index,
    required this.title,
    required this.start,
    required this.end,
  });

  final int index;
  final String title;
  final double start, end;

  /// What the person reads: the title, or "Chapter N" when the book gives none.
  String get label => title.trim().isEmpty ? 'Chapter ${index + 1}' : title;
}

/// The chapters as a list in book order, numbered from 0.
List<BookChapter> bookChapters(
  Iterable<({String title, double start, double end})> raw,
) {
  final out = <BookChapter>[];
  for (final c in raw) {
    out.add(
      BookChapter(
        index: out.length,
        title: c.title,
        start: c.start,
        end: c.end,
      ),
    );
  }
  return out;
}

/// The chapter that holds [t], or null for a book with no chapters. A time before the first chapter is in the first;
/// one past the last chapter's end is in the last. A chapter holds its start and not its end.
BookChapter? chapterOf(List<BookChapter> chapters, double t) {
  if (chapters.isEmpty) return null;
  for (final c in chapters) {
    if (t >= c.start && t < c.end) return c;
  }
  return t >= chapters.last.end ? chapters.last : chapters.first;
}

/// The part of the clip that becomes the quote.
class Portion {
  const Portion(this.start, this.end);

  final double start, end;

  double get length => end - start;

  @override
  bool operator ==(Object other) =>
      other is Portion && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'Portion($start, $end)';
}

/// The shortest portion the handles will give, so the two never cross.
const double minPortionSeconds = 1;

/// Where in the book a clip lies: [start] to [end].
class ClipSpan {
  const ClipSpan(this.start, this.end);

  final double start, end;

  /// The span of [b], or null for a row made before the portion screen (the native side did not say where its clip
  /// starts), which keeps the old way of being filed under the press.
  static ClipSpan? of(BookmarkClip b) {
    final s = b.clipStart, n = b.clipSeconds;
    if (s == null || n == null || n <= 0) return null;
    return ClipSpan(s, s + n);
  }

  Portion get whole => Portion(start, end);
}

/// [p] kept inside [span] and at least [minPortionSeconds] long.
Portion clampPortion(Portion p, ClipSpan span) {
  var s = p.start.clamp(span.start, span.end).toDouble();
  var e = p.end.clamp(span.start, span.end).toDouble();
  final room = span.end - span.start;
  final need = minPortionSeconds < room ? minPortionSeconds : room;
  if (e - s < need) {
    if (s + need <= span.end) {
      e = s + need;
    } else {
      e = span.end;
      s = e - need;
    }
  }
  return Portion(s, e);
}

/// Moves the start (or the end) by [delta] seconds, never past the other handle or out of the clip.
Portion nudge(
  Portion p,
  ClipSpan span, {
  required bool start,
  required double delta,
}) {
  if (start) {
    final hi = p.end - minPortionSeconds;
    final s = (p.start + delta).clamp(
      span.start,
      hi < span.start ? span.start : hi,
    );
    return clampPortion(Portion(s.toDouble(), p.end), span);
  }
  final lo = p.start + minPortionSeconds;
  final e = (p.end + delta).clamp(lo > span.end ? span.end : lo, span.end);
  return clampPortion(Portion(p.start, e.toDouble()), span);
}

/// Where a portion is filed: the chapter it starts in, and the chapter it ends in when that is another one.
class Filing {
  const Filing({this.start, this.end, required this.intoStartChapter});

  /// The chapter that holds the portion's start; null when the book has no chapters.
  final BookChapter? start;

  /// The chapter that holds the portion's end, only when it differs from [start].
  final BookChapter? end;

  /// Seconds from the start chapter's beginning to the portion's start; 0 with no chapters.
  final double intoStartChapter;

  bool get crosses => end != null;
}

/// The filing of [p]: its start decides the chapter (ADR-0049, answer 1), and the end chapter is kept when it is a
/// different one. A portion that ends exactly on a chapter line has not reached that chapter.
Filing filingOf(Portion p, List<BookChapter> chapters) {
  final s = chapterOf(chapters, p.start);
  if (s == null) return const Filing(intoStartChapter: 0);
  final e = chapterOf(chapters, p.end > p.start ? p.end - 0.001 : p.end);
  return Filing(
    start: s,
    end: e != null && e.index != s.index ? e : null,
    intoStartChapter: (p.start - s.start).clamp(0, double.infinity).toDouble(),
  );
}

/// What to offer when the portion reaches over a chapter line: the chapter the portion ends in, and the time its
/// start would move to. Null when the portion lies in one chapter or the book has no chapters.
///
/// The snap goes to the line of the chapter the portion ends in. That is the right chapter when the clip began in the
/// chapter before the one the reader pressed in, which is the case the screen exists for.
({BookChapter chapter, double start})? snapTarget(
  Portion p,
  List<BookChapter> chapters,
) {
  final to = filingOf(p, chapters).end;
  if (to == null) return null;
  return (chapter: to, start: to.start);
}

/// [p] with its start moved to the chapter line of [snapTarget], or [p] when there is nothing to snap to.
Portion snapped(Portion p, List<BookChapter> chapters, ClipSpan span) {
  final t = snapTarget(p, chapters);
  if (t == null) return p;
  return clampPortion(Portion(t.start, p.end), span);
}

/// A sentence in book time.
class PortionSentence {
  const PortionSentence(this.text, this.start, this.end, {this.speaker});

  final String text;
  final double start, end;

  /// Who says it: the name the reader gave the voice, else its id ("S1"); null when the voices were not told apart.
  final String? speaker;
}

/// The sentences of [b] in book time, or empty when the engine gave no times or the row has no clip bounds.
List<PortionSentence> sentencesOf(BookmarkClip b) {
  final base = b.clipStart;
  if (base == null) return const [];
  return [
    for (final s in b.sentences)
      PortionSentence(
        s.text,
        base + s.start,
        base + s.end,
        speaker: b.speakerLabel(s.speaker),
      ),
  ];
}

/// The portion that runs from sentence [first] to sentence [last] (either order). It ends where the next sentence
/// starts, so a pause after the last sentence is kept; the final sentence ends where it ends.
Portion portionFromSentences(List<PortionSentence> all, int first, int last) {
  final a = first < last ? first : last;
  final b = first < last ? last : first;
  final end = b + 1 < all.length ? all[b + 1].start : all[b].end;
  return Portion(all[a].start, end);
}

/// What is played before and after a line's own times when it is listened to.
const double lineLeadSeconds = 0.35, lineTailSeconds = 0.3;

/// The stretch to play for the line [s] of a clip lying at [span]. A line's times are where the model or an estimate
/// put its words, not the edges of its sounds, so playing exactly them can lose the first or the last one (#435). It is
/// for the ear only: what a portion holds and where it is filed come from the line's own times.
Portion lineWindow(PortionSentence s, ClipSpan span) => Portion(
  (s.start - lineLeadSeconds).clamp(span.start, span.end).toDouble(),
  (s.end + lineTailSeconds).clamp(span.start, span.end).toDouble(),
);

/// The stretch to play for the chosen portion [p]: an end that is a line's own time is given the room [lineWindow]
/// gives that line, so a portion of one line is not heard shorter than the line is. An end set by hand stays put.
Portion portionWindow(Portion p, List<PortionSentence> all, ClipSpan span) {
  bool same(double a, double b) => (a - b).abs() < 0.001;
  return Portion(
    all.any((s) => same(s.start, p.start))
        ? (p.start - lineLeadSeconds).clamp(span.start, span.end).toDouble()
        : p.start,
    all.any((s) => same(s.end, p.end))
        ? (p.end + lineTailSeconds).clamp(span.start, span.end).toDouble()
        : p.end,
  );
}

bool _startsIn(PortionSentence s, Portion p) =>
    s.start >= p.start - 0.001 && s.start < p.end;

/// The words of [p]: the sentences that start inside it, joined with a space; null when the clip has no sentence times
/// (the words are then those of the whole clip) or no sentence starts inside.
String? wordsIn(Portion p, List<PortionSentence> all) {
  final inside = [
    for (final s in all)
      if (_startsIn(s, p)) s.text.trim(),
  ];
  return inside.isEmpty ? null : inside.join(' ');
}

/// The first and the last sentence index that start inside [p], or null when none do.
({int first, int last})? coveredRange(Portion p, List<PortionSentence> all) {
  int? first, last;
  for (var i = 0; i < all.length; i++) {
    if (_startsIn(all[i], p)) {
      first ??= i;
      last = i;
    }
  }
  return first == null ? null : (first: first, last: last!);
}

/// `1:08:20–1:09:05`. [clock] writes one time.
String portionRange(Portion p, String Function(double) clock) =>
    '${clock(p.start)}–${clock(p.end)}';
