/// One choice of several as a card with a radio at its end, inside a `RadioGroup<Object>`: the choosers of a
/// person and of a work draw it.
library;

import 'package:flutter/material.dart';

import '../theme/material_surface.dart';
import 'toggles.dart';

class ChoosableCard extends StatelessWidget {
  const ChoosableCard({
    super.key,
    required this.value,
    required this.chosen,
    required this.child,
  });

  final Object value;
  final bool chosen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SurfaceCard(
        margin: EdgeInsets.zero,
        color: chosen ? scheme.secondaryContainer : null,
        child: ListTileTheme.merge(
          titleAlignment: ListTileTitleAlignment.top,
          child: AppRadioRow<Object>(
            value: value,
            title: child,
            trailing: true,
            contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          ),
        ),
      ),
    );
  }
}
