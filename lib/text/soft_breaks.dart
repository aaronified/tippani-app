import 'package:flutter/widgets.dart';

/// A zero-width space: a place a line may break, with nothing drawn.
const _breakHere = '\u200B';

/// One unbroken word as it is DRAWN: a long tag, a username, a domain. A line may then break after `/ . - _` and
/// before `@ #`, as a person would split it, and only where no such place fits does the line fall back to breaking
/// between letters (ADR-0126). Between two digits no break is offered, so "3.14" and "1.200" stay whole.
///
/// For drawing only. What is stored, shared, copied or compared is the string as given; [BreakableText] keeps the
/// spoken name as given too.
String softBreaks(String s) {
  if (s.length < 2) return s;
  final out = StringBuffer();
  bool word(int i) =>
      i >= 0 && i < s.length && s[i].trim().isNotEmpty && s[i] != _breakHere;
  bool digit(int i) => i >= 0 && i < s.length && (s.codeUnitAt(i) ^ 0x30) <= 9;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final before = (c == '@' || c == '#') && word(i - 1) && word(i + 1);
    if (before) out.write(_breakHere);
    out.write(c);
    final after =
        '/._-'.contains(c) &&
        word(i - 1) &&
        word(i + 1) &&
        !(digit(i - 1) && digit(i + 1));
    if (after) out.write(_breakHere);
  }
  return out.toString();
}

/// A [Text] of one unbroken word that breaks where a person would split it ([softBreaks]). It IS a [Text] of the word
/// as given, so whatever reads the screen's words (a screen reader, a finder) reads the word, never the drawn copy.
class BreakableText extends Text {
  const BreakableText(
    super.data, {
    super.key,
    super.style,
    super.maxLines,
    super.overflow,
    super.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final drawn = softBreaks(data!);
    // with no place to offer, this is the plain Text it already is
    if (drawn == data) return super.build(context);
    return Text(
      drawn,
      semanticsLabel: semanticsLabel ?? data,
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }
}
