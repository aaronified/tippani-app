import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import 'large_text.dart';

/// A row on a card of its own, with what can be done to it said in words at its end: a saved key (Replace, Clear), a
/// folder the server reads (Remove). The words stand beside the name while there is room and go under it at large
/// text, where they would squeeze the name into a column; they never sit under an empty band (ADR-0167).
class ActionRowCard extends StatelessWidget {
  const ActionRowCard({
    super.key,
    required this.title,
    required this.actions,
    this.subtitle,
    this.leading,
    this.onTap,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  });

  final Widget title;
  final Widget? subtitle, leading;
  final List<Widget> actions;

  /// What pressing the row itself does: the first of its actions, where it has one that changes nothing by itself.
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final under = isLargeText(context);
    return SurfaceCard(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: leading,
            title: title,
            subtitle: subtitle,
            onTap: onTap,
            // a text button has room of its own round its words, so the card leaves it less
            contentPadding: under
                ? null
                : const EdgeInsetsDirectional.only(start: 16, end: 4),
            trailing: under
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
          if (under)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(children: actions),
              ),
            ),
        ],
      ),
    );
  }
}

/// One key or credential a catalogue is asked with: its name, whether one is saved (never the key itself), and Add
/// or Replace, with Clear once there is something to clear. The phone's own keys and the server's are the same rows.
class KeyRow extends StatelessWidget {
  const KeyRow({
    super.key,
    required this.label,
    required this.state,
    required this.isSet,
    required this.onEdit,
    this.onClear,
  });

  final String label, state;

  /// Something is saved, so the row offers Replace and Clear and not Add.
  final bool isSet;
  final VoidCallback onEdit;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => ActionRowCard(
    title: Text(label),
    subtitle: Text(state),
    onTap: onEdit,
    actions: [
      Tooltip(
        message: context.tr(
          isSet ? 'settings.keys.replace.aria' : 'settings.keys.add.aria',
          {'name': label},
        ),
        child: TextButton(
          onPressed: onEdit,
          child: Text(
            context.tr(
              isSet ? 'app.account.replace' : 'common.action.add.label',
            ),
          ),
        ),
      ),
      if (isSet && onClear != null)
        TextButton(
          style: dangerTextStyle(context),
          onPressed: onClear,
          child: Text(context.tr('app.filters.clear')),
        ),
    ],
  );
}
