/// How the server compares, cleans and spells what suppliers say. Each function is the Go one of the same name (or says
/// which), so that a work looked up on the phone reads as it would from the server.
library;

/// internal/metadata/people.go normalizeWork: lower case, the subtitle after a colon or dash dropped, only ASCII
/// letters, digits and single spaces kept.
String normalizeWork(String s) {
  var t = s.trim().toLowerCase();
  final cut = t.indexOf(RegExp('[:—–]'));
  if (cut > 0) t = t.substring(0, cut);
  return t
      .replaceAll(RegExp(r'[^a-z0-9 \t]'), '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .trim();
}

/// Whether two credits could be the same person; an empty one matches anything.
bool sharesAuthorToken(String a, String b) {
  final fa = normalizeWork(a), fb = normalizeWork(b);
  if (fa.isEmpty || fb.isEmpty || fa == fb) return true;
  final seen = {
    for (final t in fa.split(' '))
      if (t.length > 2) t,
  };
  return fb.split(' ').any(seen.contains);
}

/// The year a date string begins with, or 0.
int leadingYear(String s) =>
    s.length < 4 ? 0 : (int.tryParse(s.substring(0, 4)) ?? 0);

/// An http address as https.
String httpsUrl(String u) =>
    u.startsWith('http://') ? 'https://${u.substring(7)}' : u;

/// The snippet Wikidata's search answers with, without its markup.
String stripHtml(String s) {
  final out = StringBuffer();
  var depth = 0;
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    if (c == '<') {
      depth++;
    } else if (c == '>') {
      if (depth > 0) depth--;
    } else if (depth == 0) {
      out.write(c);
    }
  }
  return out
      .toString()
      .replaceAll('&quot;', '"')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .join(' ');
}

/// internal/httpapi taxonomy_handlers.go cleanTagName: spaces collapsed, at most 64 characters.
String _cleanTag(String s) {
  final t = s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
  return t.runes.length > 64
      ? String.fromCharCodes(t.runes.take(64)).trim()
      : t;
}

/// Names split at commas, trimmed, and each kept once whatever its case.
List<String> cleanNames(List<String> names) {
  final seen = <String>{};
  return [
    for (final raw in names)
      for (final part in raw.split(','))
        if (_cleanTag(part) case final n
            when n.isNotEmpty && seen.add(n.toLowerCase()))
          n,
  ];
}

final _gameAbbrev = RegExp(r'\s*\((?:rpg|rts|tbs)\)$', caseSensitive: false);

String _titleCaseGenre(String s) {
  final t = s.trim().replaceAll(_gameAbbrev, '').trim();
  // an all-capitals word (YA, SFF) is kept as it came
  if (t.toUpperCase() == t && t.toLowerCase() != t) return t;
  return t
      .split(' ')
      .map(
        (w) =>
            w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase(),
      )
      .join(' ');
}

/// A genre list as the server stores it.
List<String> genreNames(List<String> names) =>
    cleanNames([for (final n in cleanNames(names)) _titleCaseGenre(n)]);

/// The list a check offers: cleaned, at most five, title-cased.
List<String> cappedGenres(List<String> names) {
  final c = cleanNames(names);
  return genreNames(c.length > 5 ? c.sublist(0, 5) : c);
}

/// Whether two genre lists are the same set, case aside.
bool sameGenreSet(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  final set = {for (final g in a) g.trim().toLowerCase()};
  return b.every((g) => set.contains(g.trim().toLowerCase()));
}

/// reverify_handlers.go gameTitleKey: letters and digits, lower case, the subtitle kept.
String gameTitleKey(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

/// internal/metadata/tvdb_images.go foldRole: the same, but of numbers only the digits count.
String foldRole(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{Nd}]+', unicode: true), ' ')
    .trim();

/// "Dune (2021 film)" into "Dune" and "2021 film".
(String, String) splitTitleQualifier(String title) {
  final t = title.trim();
  final i = t.lastIndexOf('(');
  if (i <= 0 || !t.endsWith(')')) return (t, '');
  return (t.substring(0, i).trim(), t.substring(i + 1, t.length - 1).trim());
}
