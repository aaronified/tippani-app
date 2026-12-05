import '../listen/mirror/edition_store.dart';
import '../listen/mirror/match.dart';
import '../sync/fingerprint.dart' show realmOfKind;
import 'models.dart';

/// Works that look like one thing held twice: the same title (and first author, when both have one) among books,
/// or among films, shows and games. A work with no author joins the one author its title has; where its title has
/// several authors it cannot say which, so it is not offered. Pure, so every rule is tested.
class DuplicateGroup {
  const DuplicateGroup(this.works, this.suggested);

  /// Two or more works, the suggested survivor first.
  final List<Work> works;

  /// The one to keep: most quotes, then most editions, then the oldest.
  final Work suggested;

  List<Work> get others => [
    for (final w in works)
      if (w.id != suggested.id) w,
  ];
}

/// [editions] says which forms of each work a source holds, so a work with an audiobook is kept in preference to a
/// bare one with the same number of quotes.
List<DuplicateGroup> findDuplicates(
  List<Work> works, {
  Map<int, int> quoteCounts = const {},
  Map<int, List<Edition>> editions = const {},
}) {
  final byTitle = <String, List<Work>>{};
  for (final w in works) {
    final t = normalise(w.title);
    if (t.isEmpty) continue;
    byTitle.putIfAbsent('${realmOfKind(w.kind)}\u0000$t', () => []).add(w);
  }
  final groups = <DuplicateGroup>[];
  for (final bucket in byTitle.values) {
    if (bucket.length < 2) continue;
    final byAuthor = <String, List<Work>>{};
    final bare = <Work>[];
    for (final w in bucket) {
      final a = firstCreator(w.creator);
      if (a.isEmpty) {
        bare.add(w);
      } else {
        byAuthor.putIfAbsent(a, () => []).add(w);
      }
    }
    final clusters = <List<Work>>[...byAuthor.values];
    if (bare.isNotEmpty) {
      if (clusters.isEmpty) {
        clusters.add(bare);
      } else if (clusters.length == 1) {
        clusters.single.addAll(bare);
      }
    }
    for (final c in clusters) {
      if (c.length < 2) continue;
      final ranked = [...c]
        ..sort((a, b) {
          final q = (quoteCounts[b.id] ?? 0).compareTo(quoteCounts[a.id] ?? 0);
          if (q != 0) return q;
          final e = (editions[b.id]?.length ?? 0).compareTo(
            editions[a.id]?.length ?? 0,
          );
          return e != 0 ? e : a.id.compareTo(b.id);
        });
      groups.add(DuplicateGroup(ranked, ranked.first));
    }
  }
  groups.sort(
    (a, b) =>
        normalise(a.suggested.title).compareTo(normalise(b.suggested.title)),
  );
  return groups;
}
