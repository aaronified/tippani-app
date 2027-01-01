import 'package:flutter/material.dart';

import '../detail/inline_edit.dart';
import '../l10n/l10n.dart';

/// The tick and the cross that end a dialog asking for a value (ADR-0170): the pair an inline edit wears. The tick
/// is named [action], the words the dialog's button had ("Save", "Fetch", "Use 1897"), and is lit while [armed]:
/// once there is something to keep or do, and it differs from what the dialog opened with. The cross is "Cancel"
/// and leaves with nothing.
class DialogKeys extends StatelessWidget {
  const DialogKeys({
    super.key,
    required this.label,
    required this.action,
    required this.armed,
    required this.onSave,
    this.onDiscard,
  });

  /// What is asked for, for the buttons' names; [action] names the tick.
  final String label, action;
  final bool armed;

  /// Null while there is nothing the tick can do (a needed box is empty, or the answer is on its way): the tick is
  /// then plain and does nothing.
  final VoidCallback? onSave;

  /// What the cross does where closing the dialog with nothing is not it.
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) => EditKeys(
    label: label,
    saveTip: action,
    discardTip: context.tr('common.action.cancel.label'),
    armed: armed && onSave != null,
    onSave: onSave ?? () {},
    onDiscard: onDiscard ?? () => Navigator.of(context).pop(),
  );
}

/// The tick and the cross at the end of a form's bar: the tick saves and is lit once the form can be saved, the cross
/// leaves without saving. The pair an inline edit and a dialog wear, so a form is confirmed the way they are.
class FormKeys extends StatelessWidget {
  const FormKeys({
    super.key,
    required this.label,
    required this.armed,
    required this.onSave,
  });

  /// What the form edits, for the buttons' names.
  final String label;
  final bool armed;

  /// Null while the form cannot be saved: the tick is then plain and does nothing.
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: DialogKeys(
      label: label,
      action: context.tr('common.action.save.label'),
      armed: armed,
      onSave: onSave,
      // as the back arrow does, through whatever the page asks before it closes
      onDiscard: () => Navigator.of(context).maybePop(),
    ),
  );
}
