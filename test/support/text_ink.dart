import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The paragraph on screen whose words contain [words]: what a reader would point at, plain or selectable.
Finder paragraphWith(String words) => find.byWidgetPredicate(
  (w) =>
      (w is RichText && w.text.toPlainText().contains(words)) ||
      (w is EditableText && w.controller.text.contains(words)),
  description: 'the text that reads "$words"',
);

/// The drawn text of [f], whichever kind of text it is.
({String text, List<Rect> Function(int, int) boxes, Offset origin}) _drawn(
  WidgetTester t,
  Finder f,
) {
  final w = t.widget(f);
  if (w is EditableText) {
    final e = t.state<EditableTextState>(f).renderEditable;
    return (
      text: w.controller.text,
      boxes: (a, b) => e
          .getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))
          .map((x) => x.toRect())
          .toList(),
      origin: e.localToGlobal(Offset.zero),
    );
  }
  final p = t.renderObject<RenderParagraph>(f);
  return (
    text: p.text.toPlainText(),
    boxes: (a, b) => p
        .getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b))
        .map((x) => x.toRect())
        .toList(),
    origin: p.localToGlobal(Offset.zero),
  );
}

/// What the paragraph found by [f] says, in the order it was written.
String said(WidgetTester t, Finder f) => _drawn(t, f).text;

/// Where on the screen the character at [index] of what [f] says is drawn.
Rect letterAt(WidgetTester t, Finder f, int index) {
  final d = _drawn(t, f);
  return d.boxes(index, index + 1).first.shift(d.origin);
}

/// Where on the screen the drawn words of [f] start and end, left to right: the ink, not the box around it.
Rect inkOf(WidgetTester t, Finder f) {
  final d = _drawn(t, f);
  return d
      .boxes(0, d.text.length)
      .reduce((a, b) => a.expandToInclude(b))
      .shift(d.origin);
}

/// Where on the screen the line of [f] that holds the character at [index] starts and ends: the ink, not the box.
Rect lineInkAt(WidgetTester t, Finder f, int index) {
  final d = _drawn(t, f);
  final at = d.boxes(index, index + 1).first;
  return d
      .boxes(0, d.text.length)
      .where((r) => r.top < at.center.dy && r.bottom > at.center.dy)
      .reduce((a, b) => a.expandToInclude(b))
      .shift(d.origin);
}

/// Where on the screen each drawn line of [f] starts and ends, top to bottom: the ink, not the box. A line cut short
/// with an ellipsis ends where its last letter does; the ellipsis itself is not a letter of the text.
List<Rect> linesOf(WidgetTester t, Finder f) {
  final d = _drawn(t, f);
  final byTop = <double, Rect>{};
  for (final r in d.boxes(0, d.text.length)) {
    final top = r.top.roundToDouble();
    byTop[top] = byTop[top]?.expandToInclude(r) ?? r;
  }
  final tops = byTop.keys.toList()..sort();
  return [for (final top in tops) byTop[top]!.shift(d.origin)];
}

/// Where the caret stands, on the screen, in the text box [field] when it is at [offset] of what is typed.
Offset caretIn(WidgetTester t, Finder field, int offset) {
  final e = t
      .state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .renderEditable;
  final r = e.getLocalRectForCaret(TextPosition(offset: offset));
  return e.localToGlobal(r.center);
}

/// Where the text box [field] is, on the screen: the box the words are typed into.
Rect boxOf(WidgetTester t, Finder field) {
  final e = t
      .state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .renderEditable;
  return e.localToGlobal(Offset.zero) & e.size;
}

/// The lines the words of [f] are drawn on, top to bottom, as a reader would copy them out: each line's letters, with
/// nothing that draws nothing (the zero-width space a break is offered with, which the test font gives a width).
List<String> drawnLines(WidgetTester t, Finder f) {
  final p = t.renderObject<RenderParagraph>(
    find.descendant(of: f, matching: find.byType(RichText)).first,
  );
  final text = p.text.toPlainText();
  final lines = <double, StringBuffer>{};
  for (var i = 0; i < text.length; i++) {
    final boxes = p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (text[i] == '\u200B' || boxes.isEmpty) continue;
    final top = boxes.first.top.roundToDouble();
    (lines[top] ??= StringBuffer()).write(text[i]);
  }
  final tops = lines.keys.toList()..sort();
  return [for (final top in tops) lines[top].toString()];
}

/// Every word on screen under [f] that a line break cuts in two, as "the text / what starts the next line". A break
/// is a place to break at a space, at a zero-width space, or after `-`, `/`, `.` or `_`.
List<String> brokenWords(WidgetTester t, Finder f) {
  final out = <String>[];
  bool breakable(String c) =>
      c.trim().isEmpty || c == '\u200B' || '-/._'.contains(c);
  void walk(RenderObject o) {
    if (o is RenderParagraph) {
      final text = o.text.toPlainText();
      var at = 0;
      double? line;
      var before = '';
      for (final c in text.characters) {
        final boxes = o.getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + c.length),
          boxHeightStyle: BoxHeightStyle.max,
        );
        at += c.length;
        if (boxes.isEmpty) {
          if (breakable(c)) before = c;
          continue;
        }
        final top = boxes.first.top;
        if (line != null &&
            top > line + 4 &&
            !breakable(before) &&
            !breakable(c) &&
            !'@#('.contains(c)) {
          out.add('$text / $c');
        }
        line = top;
        before = c;
      }
    }
    o.visitChildren(walk);
  }

  walk(t.renderObject(f));
  return out;
}
