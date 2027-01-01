import 'package:flutter/material.dart';

import '../detail/inline_edit.dart';
import '../l10n/l10n.dart';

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
    child: EditKeys(
      label: label,
      saveTip: context.tr('common.action.save.label'),
      discardTip: context.tr('common.action.cancel.label'),
      armed: armed && onSave != null,
      onSave: onSave ?? () {},
      onDiscard: () => Navigator.of(context).maybePop(),
    ),
  );
}
