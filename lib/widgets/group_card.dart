import 'package:flutter/material.dart';

import '../theme/material_surface.dart';

/// One group of a page's controls on a card of its own, so what belongs together reads as one: a connected server's
/// page has one for the connection, one for its libraries, and so on.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children});

  final List<Widget> children;

  /// Between one group's card and the next.
  static const double gap = 12;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );
}
