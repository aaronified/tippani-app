import 'package:flutter/material.dart';

import '../theme/tabler.dart';

/// The search of a page that lists things under a [ShellAppBar] (Tags, People and characters, Details and
/// duplicates): one pill in the bar, under the title, so they are drawn alike (A-094). The page puts it in the bar's
/// `bottom`, [height] tall. The server's log draws the same pill above its chips.
class BarSearch extends StatelessWidget {
  const BarSearch({
    super.key,
    required this.hintText,
    this.onChanged,
    this.controller,
    this.onSubmitted,
    this.leading,
  });

  /// The pill and the room under it.
  static const double height = 56 + 4;

  final String hintText;

  /// Narrows as it is typed; a search that asks the server waits for [onSubmitted] instead.
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;

  /// In place of the search glyph, where the glyph is also the button that asks.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: SearchBar(
      hintText: hintText,
      controller: controller,
      leading: leading ?? const Icon(Ti.search),
      textCapitalization: TextCapitalization.none,
      textInputAction: onSubmitted == null ? null : TextInputAction.search,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    ),
  );
}
