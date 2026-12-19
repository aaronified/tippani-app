import 'models.dart';
import 'work_order.dart' show naturalCompare;

/// Something on a shelf of works: a work on its own, or a stack of works that belong together.
sealed class ShelfItem {
  const ShelfItem();
}

/// A work shown on its own.
class SingleWork extends ShelfItem {
  const SingleWork(this.work);

  final Work work;
}

/// Works of one show or series, shown as one pile: its [name] (the series without its number), the works in series
/// order, and whether it is made of [episodes] (a title such as "Ep. 3: ...") or of books.
class WorkStack extends ShelfItem {
  const WorkStack({
    required this.name,
    required this.works,
    required this.episodes,
  });

  final String name;
  final List<Work> works;
  final bool episodes;

  /// The work on top of the pile: the first of the series.
  Work get first => works.first;

  /// How many of the works are finished.
  int get finished =>
      works.where((w) => w.details.status == 'completed').length;

  /// The makers named on the works, once each, for the line under the name.
  String get creators {
    final seen = <String>{};
    for (final w in works) {
      final c = w.creator.trim();
      if (c.isNotEmpty) seen.add(c);
    }
    return seen.take(2).join(', ');
  }
}

final _episodeTitle = RegExp(
  r'^\s*(ep\.?|episode|part)\s*\d+',
  caseSensitive: false,
);
final _seriesNumber = RegExp(r'\s*#\s*(\d+(?:\.\d+)?)\s*$');

/// True for a title that is an episode of something: "Ep. 1: ...", "Episode 4", "Part 2".
bool isEpisodeTitle(String title) => _episodeTitle.hasMatch(title);

/// A work's series without its number ("Mythos #3" is "Mythos"), or '' when it has none.
String seriesNameOf(Work w) =>
    w.details.series.replaceFirst(_seriesNumber, '').trim();

/// Where a work stands in its series ("Mythos #3" is 3), or null when it has no number.
double? seriesNumberOf(Work w) {
  final m = _seriesNumber.firstMatch(w.details.series);
  return m == null ? null : double.tryParse(m.group(1)!);
}

/// [works] with the ones that belong together gathered into stacks, each stack standing where its first work stood.
///
/// Books of one show (the series name, in any letter case) are stacked when two or more are there and one of them has
/// an episode title: episodes always stack. Other books of one series stack only when [series] is true. A show with a
/// single work is not a stack. Only books are stacked; a film or a game is never put in a pile.
List<ShelfItem> stackWorks(List<Work> works, {bool series = false}) {
  final byShow = <String, List<Work>>{};
  for (final w in works) {
    if (w.kind != WorkKind.book) continue;
    final name = seriesNameOf(w);
    if (name.isEmpty) continue;
    byShow.putIfAbsent(name.toLowerCase(), () => []).add(w);
  }
  final stacks = <String, WorkStack>{};
  for (final e in byShow.entries) {
    if (e.value.length < 2) continue;
    final episodes = e.value.any((w) => isEpisodeTitle(w.title));
    if (!episodes && !series) continue;
    final ordered = [...e.value]
      ..sort((a, b) {
        final x = seriesNumberOf(a), y = seriesNumberOf(b);
        if (x != null && y != null && x != y) return x.compareTo(y);
        if (x != null && y == null) return -1;
        if (x == null && y != null) return 1;
        return naturalCompare(a.title, b.title);
      });
    stacks[e.key] = WorkStack(
      name: seriesNameOf(ordered.first),
      works: ordered,
      episodes: episodes,
    );
  }
  final out = <ShelfItem>[];
  final placed = <String>{};
  for (final w in works) {
    final key = w.kind == WorkKind.book ? seriesNameOf(w).toLowerCase() : '';
    final stack = stacks[key];
    if (stack == null) {
      out.add(SingleWork(w));
    } else if (placed.add(key)) {
      out.add(stack);
    }
  }
  return out;
}
