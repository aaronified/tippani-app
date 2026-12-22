/// A span of years a work can be in, from [lo] to [hi] inclusive. Years before 1 CE are negative and there is no year 0
/// (the server's range). [EraBand.noYear] is the one band for a work with no year.
class EraBand implements Comparable<EraBand> {
  const EraBand(this.lo, this.hi);

  final int lo;
  final int hi;

  /// A work with no year. It sorts after every real span.
  static const noYear = EraBand(_none, _none);
  static const _none = 1 << 30;

  /// The four coarse eras a merge stops at. Their edges are century edges, so a band never straddles one.
  static const ancient = EraBand(-9999, 499);
  static const medieval = EraBand(500, 1499);
  static const earlyModern = EraBand(1500, 1799);
  static const modern = EraBand(1800, 9999);
  static const coarse = [ancient, medieval, earlyModern, modern];

  bool get isNoYear => lo == _none;
  bool holds(int? year) => year == null ? isNoYear : year >= lo && year <= hi;

  /// The text it is kept as and read back from.
  String get key => isNoYear ? 'none' : '$lo..$hi';

  static EraBand? fromKey(String key) {
    if (key == 'none') return noYear;
    final p = key.split('..');
    if (p.length != 2) return null;
    final a = int.tryParse(p[0]), b = int.tryParse(p[1]);
    return a == null || b == null || a > b ? null : EraBand(a, b);
  }

  @override
  bool operator ==(Object other) =>
      other is EraBand && other.lo == lo && other.hi == hi;

  @override
  int get hashCode => Object.hash(lo, hi);

  @override
  int compareTo(EraBand other) =>
      lo != other.lo ? lo.compareTo(other.lo) : hi.compareTo(other.hi);

  @override
  String toString() => key;
}

/// The century (or, with [span] 10, the decade) a year is in, as a span: 1800 to 1899 for 1850, 1 to 99 for 42,
/// -100 to -1 for -5. Before 1 CE the spans count back from it, so there is no year 0 to fall in one.
EraBand spanOf(int year, int span) {
  if (year > 0) {
    final lo = year ~/ span * span;
    return EraBand(lo == 0 ? 1 : lo, lo + span - 1);
  }
  final hi = -((-year - 1) ~/ span) * span - 1;
  return EraBand(hi - span + 1, hi);
}

/// The most works a band may hold before it is cut into decades, and the fewest it may hold before it is joined to a
/// neighbour.
const eraSplitAbove = 24;
const eraMergeBelow = 3;

/// The bands a library's works are grouped into, oldest first (not including [EraBand.noYear]).
///
/// Every century is a band to begin with. A band with fewer than [eraMergeBelow] works is joined to its neighbour
/// with fewer works, never across the edge of Ancient (before 500), Medieval (500 to 1499), Early modern (1500 to 1799)
/// or Modern (1800 on), so what is left of a thin stretch is at most one of those four. A century with more than
/// [eraSplitAbove] works is cut into decades, and thin decades are joined in turn within it.
List<EraBand> eraBands(Iterable<int?> yearsIn) {
  final years = yearsIn.toList();
  final centuries = <EraBand, int>{};
  for (final y in years) {
    if (y == null) continue;
    final c = spanOf(y, 100);
    centuries[c] = (centuries[c] ?? 0) + 1;
  }
  final out = <EraBand>[];
  for (final era in EraBand.coarse) {
    final inEra = [
      for (final e in centuries.entries)
        if (e.key.lo >= era.lo && e.key.hi <= era.hi) e,
    ]..sort((a, b) => a.key.compareTo(b.key));
    if (inEra.isEmpty) continue;
    final merged = _merge([for (final e in inEra) (e.key, e.value)]);
    if (merged.length == 1 && merged.single.$3 > 1) {
      // the whole era came down to one band: it is the era
      out.add(era);
      continue;
    }
    for (final (band, n, joined) in merged) {
      if (joined > 1 || n <= eraSplitAbove) {
        out.add(band);
        continue;
      }
      // one century too full for one heading: its decades
      final decades = <EraBand, int>{};
      for (final y in years) {
        if (y != null && band.holds(y)) {
          final d = spanOf(y, 10);
          decades[d] = (decades[d] ?? 0) + 1;
        }
      }
      final inCentury = decades.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      out.addAll([
        for (final (d, _, _) in _merge([
          for (final e in inCentury) (e.key, e.value),
        ]))
          d,
      ]);
    }
  }
  return out;
}

/// Joins the thinnest band under [eraMergeBelow] to its thinner neighbour until none is thin or one is left. Each
/// result is its span, its works and how many of the starting bands it holds.
List<(EraBand, int, int)> _merge(List<(EraBand, int)> start) {
  final bands = [for (final (b, n) in start) (b, n, 1)];
  while (bands.length > 1) {
    var thin = -1;
    for (var i = 0; i < bands.length; i++) {
      if (bands[i].$2 < eraMergeBelow &&
          (thin < 0 || bands[i].$2 < bands[thin].$2)) {
        thin = i;
      }
    }
    if (thin < 0) break;
    final before = thin > 0 ? bands[thin - 1].$2 : null;
    final after = thin < bands.length - 1 ? bands[thin + 1].$2 : null;
    final into = after == null || (before != null && before <= after)
        ? thin - 1
        : thin + 1;
    final a = into < thin ? bands[into] : bands[thin];
    final b = into < thin ? bands[thin] : bands[into];
    bands[into < thin ? into : thin] = (
      EraBand(a.$1.lo, b.$1.hi),
      a.$2 + b.$2,
      a.$3 + b.$3,
    );
    bands.removeAt(into < thin ? thin : into);
  }
  return bands;
}

/// The band in [bands] a work of [year] is in, or null.
EraBand? bandOf(List<EraBand> bands, int? year) {
  if (year == null) return EraBand.noYear;
  for (final b in bands) {
    if (b.holds(year)) return b;
  }
  return null;
}
