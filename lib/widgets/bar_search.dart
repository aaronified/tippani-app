import 'package:flutter/material.dart';

import '../theme/tabler.dart';

/// The search of a page that lists things under a [ShellAppBar] (Tags, People and characters, Details and
/// duplicates): one pill in the bar, under the title, so the three are drawn alike (A-094). The page puts it in the
/// bar's `bottom`, [height] tall.
class BarSearch extends StatelessWidget {
  const BarSearch({super.key, required this.hintText, required this.onChanged});

  /// The pill and the room under it.
  static const double height = 56 + 4;

  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: SearchBar(
      hintText: hintText,
      leading: const Icon(Ti.search),
      textCapitalization: TextCapitalization.none,
      onChanged: onChanged,
    ),
  );
}
