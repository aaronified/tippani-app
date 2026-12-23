/// How a name files on a shelf: what the sort goes by and what the rail beside the list says, kept in one place so the
/// two agree.
library;

final _named = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// [name] as a shelf files it, for sorting it: without the marks it opens with (a quote, a bracket, a hash) and with
/// a Latin letter's accent taken off, so that the list is in the order the rail over it says ([railLetter]). A name of
/// nothing but marks and pictures is left as it is.
String shelfFiling(String name) {
  final at = name.indexOf(_named);
  if (at < 0) return name;
  final rest = name.substring(at);
  var out = '';
  var changed = false;
  for (final c in rest.split('')) {
    final base = _marked[c.toUpperCase()];
    out += base ?? c;
    changed = changed || base != null;
  }
  return changed ? out : rest;
}

/// The Latin capital a name files under, 'A' to 'Z', or '#' for everything else: digits, punctuation and every other
/// script share the one section, so a library with Bengali and Greek titles has one more stop on the rail and not a
/// letter for each alphabet. A letter with a mark (É, Ü, Ñ) files under its base letter.
String railLetter(String name) {
  for (final r in name.trim().runes) {
    final c = String.fromCharCode(r);
    final u = c.toUpperCase();
    if (u.length == 1) {
      final k = u.codeUnitAt(0);
      if (k >= 0x41 && k <= 0x5A) return u;
      final base = _marked[u];
      if (base != null) return base;
      if (_named.hasMatch(c)) return '#';
      // a leading quote, bracket or dash is skipped: it is not what the name is filed under
      continue;
    }
    if (c == 'ß') return 'S';
    if (_named.hasMatch(c)) return '#';
  }
  return '#';
}

const _bases = {
  'A': 'ÀÁÂÃÄÅĀĂĄǍ',
  'C': 'ÇĆĈĊČ',
  'D': 'ĎĐ',
  'E': 'ÈÉÊËĒĔĖĘĚ',
  'G': 'ĜĞĠĢ',
  'H': 'ĤĦ',
  'I': 'ÌÍÎÏĨĪĬĮİ',
  'J': 'Ĵ',
  'K': 'Ķ',
  'L': 'ĹĻĽĿŁ',
  'N': 'ÑŃŅŇ',
  'O': 'ÒÓÔÕÖØŌŎŐ',
  'R': 'ŔŖŘ',
  'S': 'ŚŜŞŠȘ',
  'T': 'ŢŤŦȚ',
  'U': 'ÙÚÛÜŨŪŬŮŰŲ',
  'W': 'Ŵ',
  'Y': 'ÝŶŸ',
  'Z': 'ŹŻŽ',
};

final Map<String, String> _marked = {
  for (final e in _bases.entries)
    for (final ch in e.value.split('')) ch: e.key,
  'Æ': 'A',
  'Œ': 'O',
};
