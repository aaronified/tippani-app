import 'package:flutter/widgets.dart' show StringCharacters;

/// The most letters one passage (the quote, its translation or its note) carries on a share picture (ADR-0125).
/// About a full card of the quote's own type; past it the picture is a strip no app shows legibly.
const pictureMostLetters = 1200;

/// The most lines one passage carries, so a poem of short lines is bounded as a page of prose is.
const pictureMostLines = 30;

/// A passage as the picture prints it: whole when it fits, otherwise cut at the last space before the bound and
/// ended with an ellipsis, and [cut] says so. Only the picture is cut; the text that is shared or copied is whole.
class PictureCut {
  const PictureCut(this.text, {required this.cut});
  final String text;
  final bool cut;
}

PictureCut cutForPicture(
  String text, {
  int most = pictureMostLetters,
  int lines = pictureMostLines,
}) {
  var end = text.length;
  // the line bound first: the start of the line past the last one kept
  var seen = 0;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A && ++seen == lines) {
      end = i;
      break;
    }
  }
  // then the letter bound, counted in what a reader sees as letters, so a Bengali conjunct is never split
  final letters = text.substring(0, end).characters;
  if (letters.length > most) end = letters.take(most).string.length;
  if (end >= text.length) return PictureCut(text, cut: false);
  var kept = text.substring(0, end);
  // back to the last space, unless that loses more than a fifth of what is kept (a passage with no spaces)
  final space = kept.lastIndexOf(RegExp(r'\s'));
  if (space > kept.length * 4 ~/ 5) kept = kept.substring(0, space);
  kept = kept.replaceFirst(RegExp(r'[\s,;:.\-–—…]+$'), '');
  return PictureCut('$kept…', cut: true);
}
