import 'models.dart';
import 'work_order.dart' show compareNaturalKeys, naturalCompare, naturalKey;
import 'filing.dart';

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
/// order, their [kind] (a book or a show), and whether it is made of [episodes] (a title such as "Ep. 3: ...", or any
/// show's works) or of whole books.
class WorkStack extends ShelfItem {
  const WorkStack({
    required this.name,
    required this.works,
    required this.episodes,
    this.kind = WorkKind.book,
  });

  final String name;
  final List<Work> works;
  final bool episodes;
  final WorkKind kind;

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

/// Whether works of [kind] are ever piled: books and shows are (ADR-0120), a film or a game never is.
bool stacksKind(WorkKind kind) =>
    kind == WorkKind.book || kind == WorkKind.show;

/// The pile [w] would go in: its kind and its series name in lower case, or '' for a work that is never piled. A book
/// and a show of one name are two piles.
String _stackKey(Work w) {
  if (!stacksKind(w.kind)) return '';
  final name = seriesNameOf(w);
  return name.isEmpty ? '' : '${w.kind.name}:${name.toLowerCase()}';
}

/// [works] with the ones that belong together gathered into stacks, each stack standing where its first work stood.
///
/// Works of one show (the series name, in any letter case) are stacked when two or more are there. A show's works in
/// one series are its episodes, so they always stack (ADR-0120). Books of one series always stack when one of them has
/// an episode title ("Part 2", a book read in parts); other books of one series stack only when [series] is true. A
/// series with a single work is not a stack. A film or a game is never put in a pile.
List<ShelfItem> stackWorks(List<Work> works, {bool series = false}) {
  final byShow = <String, List<Work>>{};
  for (final w in works) {
    final key = _stackKey(w);
    if (key.isEmpty) continue;
    byShow.putIfAbsent(key, () => []).add(w);
  }
  final stacks = <String, WorkStack>{};
  for (final e in byShow.entries) {
    if (e.value.length < 2) continue;
    final kind = e.value.first.kind;
    final episodes =
        kind == WorkKind.show || e.value.any((w) => isEpisodeTitle(w.title));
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
      kind: kind,
    );
  }
  final out = <ShelfItem>[];
  final placed = <String>{};
  for (final w in works) {
    final key = _stackKey(w);
    final stack = stacks[key];
    if (stack == null) {
      out.add(SingleWork(w));
    } else if (placed.add(key)) {
      out.add(stack);
    }
  }
  return out;
}

/// The name a shelf item is known by, as its card prints it: a work's title, a pile's show.
String shelfTitleOf(ShelfItem item) => switch (item) {
  SingleWork(:final work) => work.title,
  final WorkStack stack => stack.name,
};

/// [items] in the order of the names their cards print ([shelfTitleOf]), for a shelf sorted by title: a pile stands
/// under its show's name ("The Endless Show" with the T's), not under its first episode's ("Episode 1" with the E's).
List<ShelfItem> byShelfTitle(List<ShelfItem> items) {
  final keyed = [
    for (var i = 0; i < items.length; i++)
      (
        item: items[i],
        at: i,
        key: naturalKey(shelfFiling(shelfTitleOf(items[i]))),
      ),
  ];
  keyed.sort((a, b) {
    final c = compareNaturalKeys(a.key, b.key);
    return c != 0 ? c : a.at.compareTo(b.at);
  });
  return [for (final k in keyed) k.item];
}
