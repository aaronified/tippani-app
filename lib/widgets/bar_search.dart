import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tabler.dart';
import 'large_text.dart';

/// The search of a page that lists things under a [ShellAppBar] (Tags, People and characters, Details and
/// duplicates): one pill in the bar, under the title, so they are drawn alike (A-094). The page puts it in the bar's
/// `bottom`, [heightFor] tall. The server's log draws the same pill above its chips.
class BarSearch extends StatelessWidget {
  const BarSearch({
    super.key,
    required this.hintText,
    this.onChanged,
    this.controller,
    this.onSubmitted,
    this.leading,
    this.focusNode,
    this.trailing,
    this.onTap,
  });

  final FocusNode? focusNode;

  /// At the pill's end: a way to clear it.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// The pill at normal text, and the room under it.
  static const double _pill = 56, _under = 4;

  /// What stands either side of the hint: the bar's margins and the pill's, its glyph and its padding.
  static const double _beside = 100;

  final String hintText;

  /// Narrows as it is typed; a search that asks the server waits for [onSubmitted] instead.
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;

  /// In place of the search glyph, where the glyph is also the button that asks.
  final Widget? leading;

  /// How tall the pill and the room under it are in a bar, for a hint of [hintText]: taller where large text takes
  /// the hint onto a second line. [context] is the page's.
  static double heightFor(BuildContext context, String hintText) {
    if (!isLargeText(context)) return _pill + _under;
    final (lines, line) = _measure(
      context,
      hintText,
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: barTextScale),
    );
    return _height(lines, line) + _under;
  }

  static double _height(int lines, double line) =>
      lines < 2 ? _pill : math.max(_pill, lines * line + 16);

  /// The lines [hint] takes in the pill, and how tall one is.
  static (int, double) _measure(
    BuildContext context,
    String hint,
    TextScaler scaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: hint, style: Theme.of(context).textTheme.bodyLarge),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout(maxWidth: MediaQuery.sizeOf(context).width - _beside);
    final lines = painter.computeLineMetrics().length;
    final line = painter.preferredLineHeight;
    painter.dispose();
    return (lines, line);
  }

  @override
  Widget build(BuildContext context) {
    final (lines, line) = isLargeText(context)
        ? _measure(context, hintText, MediaQuery.textScalerOf(context))
        : (1, 0.0);
    final height = _height(lines, line);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, _under),
      // the pill's own field takes its number of hint lines from the theme
      child: InputDecorationTheme(
        data: InputDecorationTheme.of(context)
            .copyWith(hintMaxLines: lines > 1 ? lines : null),
        child: SearchBar(
          hintText: hintText,
          controller: controller,
          focusNode: focusNode,
          onTap: onTap,
          trailing: trailing == null ? null : [trailing!],
          leading: leading ?? const Icon(Ti.search),
          constraints: height > _pill
              ? BoxConstraints(minWidth: 360, maxWidth: 800, minHeight: height)
              : null,
          textCapitalization: TextCapitalization.none,
          textInputAction: onSubmitted == null ? null : TextInputAction.search,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ),
    );
  }
}
