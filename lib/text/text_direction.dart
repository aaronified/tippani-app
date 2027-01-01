/// Which way a piece of the library's text reads: the direction belongs to the text, not to the app.
///
/// A quote's own language decides; where the language is unknown, the first strong character does, as the Unicode
/// bidi algorithm's paragraph rule (P2/P3) would. The app's own interface never mirrors: its two languages, English and
/// Bengali, both read left to right, so only the text a reader kept — words, titles, names, notes — turns. Every
/// screen that prints such text asks here rather than keeping its own guess, so an Arabic quote reads the same way on
/// a card, in the reader, on its page, in the editor and on a share picture.
library;

import 'package:flutter/material.dart';

import '../translate/translate_service.dart' show languageCode;
import 'language_names.dart';

/// Languages written right to left, by ISO 639 code.
const _rtlLanguages = {
  'ar', // Arabic
  'arc', // Aramaic
  'ckb', // Central Kurdish
  'dv', // Divehi
  'fa', // Persian
  'he', // Hebrew
  'iw', // Hebrew, the old code
  'ks', // Kashmiri
  'ps', // Pashto
  'sd', // Sindhi
  'syr', // Syriac
  'ug', // Uyghur
  'ur', // Urdu
  'yi', // Yiddish
  'ji', // Yiddish, the old code
  // and the three-letter codes some readers and imports use
  'ara', 'heb', 'fas', 'per', 'urd', 'pus', 'snd', 'uig', 'yid', 'div',
};

/// Codes that name no language ("undetermined", "multiple", "no linguistic content"): the words decide.
const _noLanguage = {'und', 'mul', 'mis', 'zxx'};

/// The same languages by the English names a reader may have typed instead of a code.
const _rtlNames = {
  'arabic',
  'dhivehi',
  'divehi',
  'farsi',
  'hebrew',
  'pashto',
  'persian',
  'sindhi',
  'syriac',
  'urdu',
  'uyghur',
  'yiddish',
};

/// The direction [text] reads in. A recognised [language] ("ar", "Hebrew", "fa-IR") decides; otherwise the first
/// strong character of [text] does. Null when neither says anything (digits, punctuation, nothing at all): the text
/// then takes the direction around it.
TextDirection? textDirectionOf(String text, {String language = ''}) {
  if (_rtlNames.contains(language.trim().toLowerCase())) {
    return TextDirection.rtl;
  }
  final code = languageCode(language);
  if (code != null && !_noLanguage.contains(code)) {
    return _rtlLanguages.contains(code) ? TextDirection.rtl : TextDirection.ltr;
  }
  return firstStrongDirection(text);
}

/// The direction of the first character in [text] that has one, or null when none does.
TextDirection? firstStrongDirection(String text) {
  for (final r in text.runes) {
    if (_isRtl(r)) return TextDirection.rtl;
    if (_isLtr(r)) return TextDirection.ltr;
  }
  return null;
}

/// Hebrew, Arabic, Syriac, Thaana, NKo, Samaritan, Mandaic and their presentation forms, and the right-to-left
/// historic scripts past the first plane.
bool _isRtl(int r) =>
    (r >= 0x0590 && r <= 0x08FF && !_isArabicDigit(r)) ||
    (r >= 0xFB1D && r <= 0xFDFF) ||
    (r >= 0xFE70 && r <= 0xFEFF) ||
    (r >= 0x10800 && r <= 0x10FFF) ||
    (r >= 0x1E800 && r <= 0x1EFFF);

/// Arabic-Indic digits are numbers, not letters: they lean the way the text around them does and decide nothing.
bool _isArabicDigit(int r) =>
    (r >= 0x0660 && r <= 0x0669) || (r >= 0x06F0 && r <= 0x06F9);

/// A letter of a left-to-right script. Spaces, digits, punctuation, symbols, combining marks and emoji are neutral.
bool _isLtr(int r) {
  if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) return true;
  if (r < 0xC0 || r == 0xD7 || r == 0xF7) return false;
  if (r >= 0x0300 && r <= 0x036F) return false; // combining marks
  if (r >= 0x0590 && r <= 0x08FF) return false; // right-to-left scripts' digits
  if (r >= 0x2000 && r <= 0x2BFF) return false; // punctuation, symbols, arrows
  if (r >= 0x3000 && r <= 0x303F) return false; // CJK punctuation
  if (r >= 0xFE00 && r <= 0xFE6F) return false; // variation selectors
  if (r >= 0xFF00 && r <= 0xFF20) return false; // full-width punctuation
  if (r >= 0x1F000 && r <= 0x1FFFF) return false; // emoji
  return !_isRtl(r);
}

/// [text] between quotation marks (“ and ” unless [wrapped] says otherwise), with the marks facing the right way
/// for [direction].
///
/// A mark that is not mirrored by the bidi algorithm (“ ” ‘ ’, unlike « » which are) would land at the right ends of
/// right-to-left text and still curl the left-to-right way, so for such text the pair is swapped: the opening mark
/// at the right edge then curls towards the words, as it does at the left edge of English. [wrapped] is the whole
/// string when it comes from a translation ("“{quote}”"): only the marks around [text] are turned, never an
/// apostrophe inside it.
String inQuoteMarks(String text, TextDirection? direction, {String? wrapped}) {
  final whole = wrapped ?? '“$text”';
  if (direction != TextDirection.rtl) return whole;
  final at = whole.indexOf(text);
  if (at < 0) return whole;
  String turn(String s) => String.fromCharCodes(
    s.runes.map(
      (r) => switch (r) {
        0x201C => 0x201D,
        0x201D => 0x201C,
        0x2018 => 0x2019,
        0x2019 => 0x2018,
        _ => r,
      },
    ),
  );
  return turn(whole.substring(0, at)) +
      text +
      turn(whole.substring(at + text.length));
}

/// The comma that joins [names] in a list, in the script of the names: Arabic script takes its own comma (، ), every
/// other script the Latin one. Hebrew writes the Latin comma, so it is not a question of direction alone.
String listComma(Iterable<String> names) {
  for (final n in names) {
    for (final r in n.runes) {
      if (_isArabicScript(r)) return '، ';
      if (_isRtl(r) || _isLtr(r)) return ', ';
    }
  }
  return ', ';
}

bool _isArabicScript(int r) =>
    ((r >= 0x0600 && r <= 0x06FF) && !_isArabicDigit(r)) ||
    (r >= 0x0750 && r <= 0x077F) ||
    (r >= 0x08A0 && r <= 0x08FF) ||
    (r >= 0xFB50 && r <= 0xFDFF) ||
    (r >= 0xFE70 && r <= 0xFEFF);

/// Lays [child] out in [direction] when that differs from the direction around it, taking the width it is offered
/// so its start edge is the right one: a right-to-left title in a left-to-right list sits against the right edge,
/// as it would on its own page. Where the two agree, or [direction] is null, [child] is returned untouched.
class OwnDirection extends StatelessWidget {
  const OwnDirection({super.key, required this.direction, required this.child});

  final TextDirection? direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final d = direction;
    if (d == null || d == Directionality.maybeOf(context)) return child;
    return Align(
      alignment: d == TextDirection.rtl
          ? Alignment.topRight
          : Alignment.topLeft,
      heightFactor: 1,
      child: Directionality(textDirection: d, child: child),
    );
  }
}

/// Text the reader kept — a quote, a title, a name, a note — drawn in its own direction: aligned to its own start,
/// cut with the ellipsis at its own end, its full stop and marks at the ends its script puts them. [language] is the
/// quote's language where there is one; titles and names have none and go by their first strong character, because a
/// work's language says what the book is written in, not what its title on this shelf is written in.
///
/// [quoted] draws the words between quotation marks facing their direction; [marks] is the translation that puts
/// them there ("“{quote}”" in English, «{quote}» in Bengali), when a screen has one.
class LibraryText extends StatelessWidget {
  const LibraryText(
    this.data, {
    super.key,
    this.language = '',
    this.style,
    this.strutStyle,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.quoted = false,
    this.marks,
    this.selectable = false,
  });

  final String data;
  final String language;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final bool quoted;
  final String Function(String words)? marks;

  /// Drawn as [SelectableText], for a page read at length (the reader), where a passage is copied a phrase at a time.
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final d = textDirectionOf(data, language: language);
    final shown = quoted || marks != null
        ? inQuoteMarks(data, d, wrapped: marks?.call(data))
        : data;
    return OwnDirection(
      direction: d,
      child: selectable
          ? SelectableText(
              shown,
              style: style,
              strutStyle: strutStyle,
              maxLines: maxLines,
              textDirection: d,
              textAlign: TextAlign.start,
            )
          : Text(
              shown,
              style: style,
              strutStyle: strutStyle,
              maxLines: maxLines,
              overflow: overflow,
              softWrap: softWrap,
              textDirection: d,
              textAlign: TextAlign.start,
            ),
    );
  }
}

/// Rebuilds [builder] with the direction of what is being typed into [controller], so a field turns with its words:
/// the first Arabic letter in an empty box sets it right to left, and clearing it gives the box back. The words'
/// language is [language] where it is known, or what is typed in [languageField] on a form that asks for it.
class TypedDirection extends StatelessWidget {
  const TypedDirection({
    super.key,
    required this.controller,
    this.language = '',
    this.languageField,
    required this.builder,
  });

  final TextEditingController controller;
  final String language;
  final TextEditingController? languageField;
  final Widget Function(BuildContext context, TextDirection? direction) builder;

  @override
  Widget build(BuildContext context) {
    final field = languageField;
    return ListenableBuilder(
      listenable: field == null
          ? controller
          : Listenable.merge([controller, field]),
      builder: (context, _) => builder(
        context,
        // a form's box holds the language by name, in the app's language
        textDirectionOf(
          controller.text,
          language: field == null ? language : languageStored(field.text),
        ),
      ),
    );
  }
}
