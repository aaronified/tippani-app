import 'package:flutter/material.dart';

import 'edge_fade_row.dart';

/// A bar's tabs, under its title and inside its one surface (ADR-0121). They scroll sideways when they do not fit, so
/// the edge they can still scroll toward fades, as every other sideways row does (ADR-0118); a tab and its count cut off
/// hard at the screen's edge read as broken (F-053).
class FadingTabs extends StatelessWidget implements PreferredSizeWidget {
  const FadingTabs(this.tabs, {super.key});

  final List<Widget> tabs;

  TabBar get _bar =>
      TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: tabs);

  @override
  Size get preferredSize => _bar.preferredSize;

  @override
  Widget build(BuildContext context) => EdgeFade(child: _bar);
}
