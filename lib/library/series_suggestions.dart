import 'package:shared_preferences/shared_preferences.dart';

import '../share/share_people.dart' show splitCredits;
import 'models.dart';
import 'work_stacks.dart' show seriesNameOf, seriesNumberOf;

/// Books by one author whose titles open with the same name, that look like one series (ADR-0091). Pure, so every rule
/// is tested. Both halves must agree: a book that only shares a word with the others, or an author who happens to
/// have three titles beginning "Death", is not suggested.
class SeriesSuggestion {
  const SeriesSuggestion({
    required this.name,
    required this.author,
    required this.works,
    required this.already,
  });

  /// The series' name, taken from the titles' own words.
  final String name;
  final String author;

  /// The books in the order they will be numbered, the ones already in the series keeping their number.
  final List<Work> works;

  /// The ids of the works that are already in a series of this name.
  final Set<int> already;

  /// The books Accept would change.
  List<Work> get toChange => [
    for (final w in works)
      if (!already.contains(w.id)) w,
  ];

  /// What "not a series" is remembered by: the author and the name. It stays dismissed however the books change.
  String get key => '${_norm(author)}|${_norm(name)}';

  /// The number each book will have: its own where it is in the series, else the next free whole number in order.
  Map<int, double> get numbers {
    final taken = <double>{
      for (final w in works)
        if (already.contains(w.id)) ?seriesNumberOf(w),
    };
    final out = <int, double>{};
    var next = 1.0;
    for (final w in works) {
      if (already.contains(w.id)) {
        final n = seriesNumberOf(w);
        if (n != null) out[w.id] = n;
        continue;
      }
      while (taken.contains(next)) {
        next++;
      }
      out[w.id] = next;
      taken.add(next);
    }
    return out;
  }
}

const _stop = {
  'the',
  'a',
  'an',
  'of',
  'and',
  'in',
  'on',
  'to',
  'at',
  'for',
  'with',
  'from',
  'by',
  'de',
  'la',
  'le',
  'les',
  'el',
};

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _spaces = RegExp(r'\s+');

/// Letters and digits in lower case, accents folded, everything else a space.
String _norm(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    var c = String.fromCharCode(r);
    final i = from.indexOf(c);
    if (i >= 0) c = to[i];
    b.write(_wordChar.hasMatch(c) ? c : ' ');
  }
  return b.toString().replaceAll(_spaces, ' ').trim();
}

/// One person, with the words in any order: "Herbert, Frank" and "Frank Herbert" are the same.
String _person(String credit) {
  final names = splitCredits(credit);
  final first = names.isEmpty ? credit : names.first;
  final words = _norm(first).split(' ')..sort();
  return words.join(' ');
}

class _Book {
  _Book(this.work)
    : words = [
        for (final m in RegExp(r"[^\s]+").allMatches(work.title)) m.group(0)!,
      ] {
    final n = <String>[];
    final orig = <String>[];
    for (final w in words) {
      final t = _norm(w);
      if (t.isEmpty) continue;
      n.add(t);
      orig.add(w);
    }
    // a leading article is not part of a series' name
    var skip = 0;
    while (skip < n.length - 1 &&
        const {'the', 'a', 'an', 'le', 'la', 'les', 'el'}.contains(n[skip])) {
      skip++;
    }
    norm = n.sublist(skip);
    shown = orig.sublist(skip);
  }

  final Work work;
  final List<String> words;
  late final List<String> norm;
  late final List<String> shown;
}

/// The suggestions among [works], most books first. [dismissed] are the keys of those the reader said are not series.
List<SeriesSuggestion> findSeriesSuggestions(
  List<Work> works, {
  Set<String> dismissed = const {},
}) {
  final byAuthor = <String, List<_Book>>{};
  for (final w in works) {
    if (w.kind != WorkKind.book || w.creator.trim().isEmpty) continue;
    final b = _Book(w);
    if (b.norm.isEmpty) continue;
    byAuthor.putIfAbsent(_person(w.creator), () => []).add(b);
  }
  final out = <SeriesSuggestion>[];
  for (final books in byAuthor.values) {
    if (books.length < 2) continue;
    out.addAll(_forAuthor(books, dismissed));
  }
  out.sort((a, b) => b.works.length.compareTo(a.works.length));
  return out;
}

List<SeriesSuggestion> _forAuthor(List<_Book> books, Set<String> dismissed) {
  // how many books open with each run of words
  // and which: a seed reads its members from here instead of testing every book of the author again
  final starts = <String, List<_Book>>{};
  for (final b in books) {
    for (var k = 1; k <= b.norm.length; k++) {
      final first = b.norm.first;
      if (k == 1 && (_stop.contains(first) || first.length < 4)) continue;
      starts.putIfAbsent(b.norm.take(k).join(' '), () => []).add(b);
    }
  }
  final used = <int>{};
  final found = <SeriesSuggestion>[];
  // the shortest run that at least two books share opens a cluster; it is then extended while every member agrees
  final seeds = starts.entries.where((e) => e.value.length >= 2).toList()
    ..sort((a, b) {
      final la = a.key.split(' ').length, lb = b.key.split(' ').length;
      return la != lb
          ? la.compareTo(lb)
          : b.value.length.compareTo(a.value.length);
    });
  for (final seed in seeds) {
    final members = [
      for (final b in seed.value)
        if (!used.contains(b.work.id)) b,
    ];
    if (members.length < 2) continue;
    // extend the name by the words every member has next
    var k = seed.key.split(' ').length;
    while (members.every((b) => b.norm.length > k) &&
        members.every((b) => b.norm[k] == members.first.norm[k])) {
      k++;
    }
    var name = members.first.shown.sublist(0, k);
    while (name.length > 1 && _stop.contains(_norm(name.last))) {
      name = name.sublist(0, name.length - 1);
    }
    final label = name.join(' ').replaceAll(RegExp(r'[\s,:;.\-–—]+$'), '');
    final key = _norm(label);
    // a book already in some other series is not drawn into this one
    final here = <_Book>[];
    final already = <int>{};
    for (final b in members) {
      final s = _norm(seriesNameOf(b.work));
      if (s.isEmpty) {
        here.add(b);
      } else if (s == key) {
        here.add(b);
        already.add(b.work.id);
      }
    }
    final fresh = here.length - already.length;
    final enough = here.length >= 3 || (here.length >= 2 && already.isNotEmpty);
    if (!enough || fresh == 0) continue;
    final author = here.first.work.creator.trim();
    final s = SeriesSuggestion(
      name: label,
      author: author,
      already: already,
      works: _ordered([for (final b in here) b.work], already),
    );
    if (dismissed.contains(s.key)) continue;
    used.addAll(members.map((b) => b.work.id));
    found.add(s);
  }
  return found;
}

/// In the series' own order where the books have a number, then by a number in the title, then by year, then by title.
List<Work> _ordered(List<Work> works, Set<int> already) {
  double? inTitle(Work w) {
    final m = RegExp(r'(\d+)\s*$').firstMatch(w.title.trim());
    return m == null ? null : double.tryParse(m.group(1)!);
  }

  double? rank(Work w) =>
      already.contains(w.id) ? seriesNumberOf(w) : inTitle(w);
  final out = [...works]
    ..sort((a, b) {
      final x = rank(a), y = rank(b);
      if (x != null && y != null && x != y) return x.compareTo(y);
      if (x != null && y == null) return -1;
      if (x == null && y != null) return 1;
      final ya = a.year, yb = b.year;
      if (ya != null && yb != null && ya != yb) return ya.compareTo(yb);
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
  return out;
}

/// The suggestions the reader said are not series, kept on the phone by [SeriesSuggestion.key].
class DismissedSeries {
  static const _key = 'series.dismissed';

  static Future<Set<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key)?.toSet() ??
      <String>{};

  static Future<void> add(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [...?prefs.getStringList(_key), key]);
  }
}
