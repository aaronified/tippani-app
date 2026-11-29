import 'package:flutter/material.dart';

import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// A menu item with a check mark beside it when it is the current choice. Every menu in the app uses this one, so the
/// mark is the same Tabler check everywhere (Flutter's CheckedPopupMenuItem draws a Material font glyph) and the words
/// start at the same place whether or not the item is checked.
class CheckItem<T> extends PopupMenuItem<T> {
  CheckItem({
    super.key,
    super.value,
    super.enabled,
    required bool checked,
    required Widget child,
  }) : super(
         child: Semantics(
           checked: checked,
           child: Row(
             children: [
               SizedBox.square(
                 dimension: IconSizes.standard,
                 child: checked ? const Icon(Ti.check) : null,
               ),
               const SizedBox(width: 12),
               Expanded(child: child),
             ],
           ),
         ),
       );
}
