import 'package:flutter/material.dart';

import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// A menu item with a check mark beside it when it is the current choice, on a tint inset from the menu's edges. Every
/// menu in the app uses this one, so the mark is the same Tabler check everywhere (Flutter's CheckedPopupMenuItem draws
/// a Material font glyph) and the words start at the same place whether or not the item is checked.
///
/// The menu is given no `initialValue`: Flutter would paint a square grey band behind that row, over this tint.
class CheckItem<T> extends PopupMenuItem<T> {
  CheckItem({
    super.key,
    super.value,
    super.enabled,
    required bool checked,
    required Widget child,
  }) : super(
         padding: EdgeInsets.zero,
         child: _Choice(checked: checked, child: child),
       );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.checked, required this.child});

  final bool checked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = Row(
      children: [
        SizedBox.square(
          // the tick grows with the reader's text, and its place with it
          dimension: MediaQuery.textScalerOf(context).scale(IconSizes.standard),
          child: checked ? const Icon(Ti.check) : null,
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
    return Semantics(
      checked: checked,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        constraints: const BoxConstraints(minHeight: 44),
        alignment: AlignmentDirectional.centerStart,
        decoration: !checked
            ? null
            : BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
        child: !checked
            ? row
            : IconTheme.merge(
                data: IconThemeData(color: scheme.onSecondaryContainer),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: scheme.onSecondaryContainer),
                  child: row,
                ),
              ),
      ),
    );
  }
}
