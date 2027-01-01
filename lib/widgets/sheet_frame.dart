import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'edge_fade_row.dart';
import 'above_keyboard.dart';

/// A sheet's frame: its name, the fields scrolling under it, and, where it has one, the press that does the thing
/// held at the foot beside Cancel, so neither is at the end of a long form (ADR-0133). Rides above the keyboard.
/// Opened with the drag handle (`showDragHandle: true`), which is the sheet's top; one frame, so a sheet that asks
/// something looks like every other sheet that does.
Widget sheetFrame(
  BuildContext context,
  String title,
  List<Widget> children, {
  Widget? action,
}) => AboveKeyboard(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      Flexible(
        child: VerticalEdgeFade(
          child: SingleChildScrollView(
            // a field's floating label stands above its box, and the scroll view would cut the first one's off
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
      if (action != null)
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.tr('common.action.cancel.label')),
                ),
                action,
              ],
            ),
          ),
        ),
    ],
  ),
);
