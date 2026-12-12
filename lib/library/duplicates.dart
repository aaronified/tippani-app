import '../listen/mirror/edition_store.dart';
import '../listen/mirror/match.dart';
import '../search/typo_correct.dart' show editDistance;
import '../sync/fingerprint.dart' show realmOfKind;
import 'models.dart';

/// Works that look like one thing held twice. Pure, so every rule is tested.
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

  /// What "not duplicates" is remembered by: the works in the group. A group that gains a work is a new question.
  String get key => ([for (final w in works) w.id]..sort()).join(',');
}

/// How many edits apart two normalised titles may be and still be one book spelt two ways: none under 5 letters,
/// one under 12, two beyond.
int _budget(int shorter) => shorter < 5
    ? 0
    : shorter < 12
    ? 1
    : 2;

/// A title without the words that name a format or a printing, in brackets or after a dash or colon:
/// "Gardens of the Moon (Unabridged)" is "Gardens of the Moon". Only these words go; "(Book 1)" stays, because
/// it tells volumes apart.
final _qualifier = RegExp(
  r'\s*[\(\[][^)\]]*\b(unabridged|abridged|audiobook|audio|ebook|kindle|illustrated|annotated|revised|reissue|'
  r'edition|tie-in)\b[^)\]]*[\)\]]'
  r'|\s*[-:–—]\s*(unabridged|abridged|audiobook|a novel)\s*$',
  caseSensitive: false,
);

String _title(String raw) => normalise(raw.replaceAll(_qualifier, ''));

/// The series a source writes after a title: in brackets with a number or a series word, after a colon as a book number
/// or a series name ending in its number, or as a dash or colon then "Book Two of …". Only a bracket that carries a number
/// or a series word counts, so a qualifier stays [_qualifier]'s and a real subtitle is left alone.
final _seriesTag = RegExp(
  r'\s*[\(\[][^)\]]*(?:\d|\b(?:book|vol|volume|series|saga|trilogy|cycle|chronicles)\b)[^)\]]*[\)\]]\s*$'
  r'|\s*[:–—-]\s*(?:book|volume|vol|part)\s+\w+\b.*$'
  r'|\s*:\s*[^:]*\S\s+\d+\s*$',
  caseSensitive: false,
);

/// The title with its series tag taken off, or the title itself when it has none.
String _core(String raw) =>
    normalise(raw.replaceAll(_qualifier, '').replaceFirst(_seriesTag, ''));

bool _tagged(String raw) => raw.replaceAll(_qualifier, '').contains(_seriesTag);

String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

/// Two normalised titles that are the same or one slip apart. Titles that differ in a number are volumes ("Book 1",
/// "Book 2"), never a slip.
bool titlesNear(String a, String b) {
  if (a == b) return true;
  if (a.isEmpty || b.isEmpty || _digits(a) != _digits(b)) return false;
  final budget = _budget(a.length < b.length ? a.length : b.length);
  if (budget == 0) return false;
  return editDistance(a.runes.toList(), b.runes.toList(), budget, false) <=
      budget;
}

/// Groups of works of one family (books together; films, shows and games together) with the same title, or a
/// title one slip apart, and the same first author. A work with no author joins the one author its title has, and
/// is not guessed among several. [dismissed] holds the [DuplicateGroup.key]s the reader said are not duplicates.
///
/// [editions] says which forms of each work a source holds, so a work with an audiobook is kept in preference to a
/// bare one with the same number of quotes.
List<DuplicateGroup> findDuplicates(
  List<Work> works, {
  Map<int, int> quoteCounts = const {},
  Map<int, List<Edition>> editions = const {},
  Set<String> dismissed = const {},
}) {
  final byRealm = <Object, List<Work>>{};
  for (final w in works) {
    if (_title(w.title).isEmpty) continue;
    byRealm.putIfAbsent(realmOfKind(w.kind), () => []).add(w);
  }
  final groups = <DuplicateGroup>[];
  for (final family in byRealm.values) {
    final title = {for (final w in family) w.id: _title(w.title)};
    final author = {for (final w in family) w.id: firstCreator(w.creator)};
    final parent = {for (final w in family) w.id: w.id};
    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]!]!;
        x = parent[x]!;
      }
      return x;
    }

    void join(int a, int b) => parent[find(a)] = find(b);

    final core = {for (final w in family) w.id: _core(w.title)};
    final tagged = {for (final w in family) w.id: _tagged(w.title)};

    bool near(Work a, Work b) {
      final x = title[a.id]!, y = title[b.id]!;
      // one source names the series after the title and the other does not: the same book. Two that both name one
      // are compared as they stand, because "(Book 1)" and "(Book 2)" are different books.
      if (tagged[a.id] != tagged[b.id] &&
          core[a.id]!.isNotEmpty &&
          core[a.id] == core[b.id]) {
        return true;
      }
      if ((x.length - y.length).abs() > 2) return false;
      return titlesNear(x, y);
    }

    final named = [
      for (final w in family)
        if (author[w.id]!.isNotEmpty) w,
    ];
    final bare = [
      for (final w in family)
        if (author[w.id]!.isEmpty) w,
    ];
    for (var i = 0; i < named.length; i++) {
      for (var j = i + 1; j < named.length; j++) {
        if (author[named[i].id] == author[named[j].id] &&
            near(named[i], named[j])) {
          join(named[i].id, named[j].id);
        }
      }
    }
    // a work with no author goes to the only group of authored works its title fits, else only to its own kind
    for (final b in bare) {
      final roots = {
        for (final n in named)
          if (near(b, n)) find(n.id),
      };
      if (roots.length == 1) {
        join(b.id, roots.single);
      } else if (roots.isEmpty) {
        for (final o in bare) {
          if (o.id != b.id && near(b, o)) join(b.id, o.id);
        }
      }
    }
    final clusters = <int, List<Work>>{};
    for (final w in family) {
      clusters.putIfAbsent(find(w.id), () => []).add(w);
    }
    for (final c in clusters.values) {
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
      final g = DuplicateGroup(ranked, ranked.first);
      if (!dismissed.contains(g.key)) groups.add(g);
    }
  }
  groups.sort(
    (a, b) => _title(a.suggested.title).compareTo(_title(b.suggested.title)),
  );
  return groups;
}
