import '../l10n/l10n.dart';
import '../text/text_direction.dart';
import 'models.dart';

/// Where in its work a quote stands, as it is shown. A book's bare number ("999", "xii", "12–14") does not say what it
/// is, so it reads "p. 999", as the web's card does; what says so itself ("p. 157", "loc. 2041", a time) is left as
/// typed. [book] is false for a quote of anything else.
String placeWords(String location, {required bool book}) {
  final at = location.trim();
  return book && _barePage.hasMatch(at)
      ? tx('app.quote.page_n', {'n': at})
      : at;
}

/// A page number, or a range of them: digits, or the small roman numerals of a book's front pages.
final _barePage = RegExp(
  r'^(?:' + _page + r')(?:\s*[-–]\s*(?:' + _page + r'))?$',
);
const _page = r'\d[\d,]*|(?=[ivxl])(?:xc|xl|l?x{0,3})(?:ix|iv|v?i{0,3})';

/// Who and what a quote is from, on one line: "Thoreau, Walden (Henry David Thoreau), Economy, p. 8". Parts
/// that are empty are left out, and nothing is invented for them.
String quoteAttribution(Quote q, Work? w) {
  final from = w == null
      ? ''
      : (w.creator.trim().isEmpty ? w.title : '${w.title} (${w.creator})');
  return [
    q.speaker,
    from,
    q.chapter,
    placeWords(q.location, book: w?.kind == WorkKind.book),
  ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(', ');
}

/// A quote as plain text to send to someone: the words in quotation marks, the translation under them if
/// there is one, then where it is from.
String quoteShareText(Quote q, Work? w) {
  final from = quoteAttribution(q, w);
  return [
    _quoted(q),
    if (q.translation.trim().isNotEmpty) q.translation.trim(),
    if (from.isNotEmpty) '— $from',
  ].join('\n');
}

/// A quote's words between quotation marks that face the way the words read.
String _quoted(Quote q) {
  final words = q.text.trim();
  return inQuoteMarks(words, textDirectionOf(words, language: q.language));
}

/// A whole work as plain text to read or send: its title line, then each chapter's quotes in reading order.
/// [quotes] must already be in reading order. The translation and the reader's note are added only when asked for.
String workShareText(
  Work w,
  List<Quote> quotes, {
  bool translations = true,
  bool notes = false,
  bool chapters = true,
  bool locations = true,
}) {
  final head = w.creator.trim().isEmpty ? w.title : '${w.title} — ${w.creator}';
  final out = StringBuffer(head);
  String? chapter;
  for (final q in quotes) {
    final c = q.chapter.trim();
    if (chapter != c) {
      chapter = c;
      if (chapters && c.isNotEmpty) out.write('\n\n$c');
    }
    out.write('\n\n${_quoted(q)}');
    if (locations && q.location.trim().isNotEmpty) {
      out.write(' (${placeWords(q.location, book: w.kind == WorkKind.book)})');
    }
    if (translations && q.translation.trim().isNotEmpty) {
      out.write('\n${q.translation.trim()}');
    }
    if (notes && q.note.trim().isNotEmpty) {
      out.write('\nNote: ${q.note.trim()}');
    }
  }
  return out.toString();
}
