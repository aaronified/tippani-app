/// internal/metadata/isbn.go: what a valid ISBN is, everything kept as ISBN-13, and in words what is wrong with one.
library;

String _strip(String s) => s.replaceAll(RegExp('[- ]'), '').toUpperCase();

bool _digits(String s) => RegExp(r'^[0-9]*$').hasMatch(s);

String _check13(String core) {
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final d = core.codeUnitAt(i) - 48;
    sum += i.isOdd ? d * 3 : d;
  }
  return '${(10 - sum % 10) % 10}';
}

(String, String) _checkIsbn(String raw) {
  final s = _strip(raw);
  if (s.isEmpty) return ('', '');
  switch (s.length) {
    case 10:
      if (!_digits(s.substring(0, 9))) {
        return (
          '',
          'an ISBN-10 is nine digits and then a digit or an X — this has letters in it',
        );
      }
      var sum = 0;
      for (var i = 0; i < 9; i++) {
        sum += (s.codeUnitAt(i) - 48) * (10 - i);
      }
      final c = s[9];
      final last = c == 'X' ? 10 : int.tryParse(c);
      if (last == null || (sum + last) % 11 != 0) {
        return (
          '',
          'this is ten characters but its last one does not check out — one of the others is probably mistyped',
        );
      }
      final core = '978${s.substring(0, 9)}';
      return (core + _check13(core), '');
    case 13:
      if (!_digits(s)) {
        return ('', 'an ISBN-13 is thirteen digits with no letters in it');
      }
      if (_check13(s.substring(0, 12)) != s.substring(12)) {
        return (
          '',
          'this is thirteen digits but the last one does not check out — one of the others is probably mistyped',
        );
      }
      return (s, '');
  }
  return (
    '',
    'an ISBN has ten or thirteen digits, and this has ${s.length} — hyphens and spaces are fine, anything else is not',
  );
}

/// The ISBN-13 of [s], or '' when it is not an ISBN.
String normalizeIsbn(String s) => _checkIsbn(s).$1;

/// Why [s] is not an ISBN, or '' when it is one (or empty).
String isbnProblem(String s) => _checkIsbn(s).$2;

/// The ISBN-10 a 978 ISBN-13 stands for, which is how Amazon names a print book's cover.
String isbn13to10(String isbn13) {
  if (isbn13.length != 13 || !_digits(isbn13) || !isbn13.startsWith('978')) {
    return '';
  }
  final core = isbn13.substring(3, 12);
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += (core.codeUnitAt(i) - 48) * (10 - i);
  }
  final check = (11 - sum % 11) % 11;
  return core + (check == 10 ? 'X' : '$check');
}
