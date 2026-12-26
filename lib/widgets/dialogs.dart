import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/danger.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'app_field.dart';

/// The fields of a dialog, one under another with the same air between each, scrolling when large text or the
/// keyboard leaves too little height for them (ADR-0132).
class DialogFields extends StatelessWidget {
  const DialogFields({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // a field's floating label stands above its box, and the scroll view would cut the first one's off
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: children,
    ),
  );
}

/// A field for a password or a key: hidden as typed, with an eye to show it.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.errorText,
    this.helperText,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? errorText, helperText;
  final bool autofocus;
  final ValueChanged<String>? onChanged, onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) => AppTextField(
    controller: widget.controller,
    autofocus: widget.autofocus,
    obscureText: !_shown,
    autocorrect: false,
    enableSuggestions: false,
    textCapitalization: TextCapitalization.none,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    label: widget.label,
    // on the border from the start: resting inside the box beside the eye, a long label was cut short at large text
    floatingLabel: FloatingLabelBehavior.always,
    error: widget.errorText,
    // a server's refusal can run to several lines at large text
    errorMaxLines: 6,
    helper: widget.helperText,
    helperMaxLines: 3,
    suffixIcon: IconButton(
      tooltip: context.tr(
        _shown ? 'app.common.hide_password' : 'app.common.show_password',
      ),
      icon: Icon(_shown ? Ti.eyeOff : Ti.eye, size: IconSizes.dense),
      onPressed: () => setState(() => _shown = !_shown),
    ),
  );
}

/// Flutter's own limits for a dialog, for one that lays out its own width.
const BoxConstraints ownWidthDialog = BoxConstraints(minWidth: 280);

/// Asks a yes or no question; true when the reader pressed [yes]. [danger] is for what deletes or discards, and
/// [no] names the way out where "Cancel" would not say what is kept.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  String? yes,
  String? no,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(no ?? context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          style: danger ? dangerFilledStyle(context) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes ?? context.tr('vocab.yes.label')),
        ),
      ],
    ),
  );
  return ok == true;
}
