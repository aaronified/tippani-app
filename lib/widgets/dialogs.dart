import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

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
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    autofocus: widget.autofocus,
    obscureText: !_shown,
    autocorrect: false,
    enableSuggestions: false,
    textCapitalization: TextCapitalization.none,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    decoration: InputDecoration(
      labelText: widget.label,
      // on the border from the start: resting inside the box beside the eye, a long label was cut short at large text
      floatingLabelBehavior: FloatingLabelBehavior.always,
      errorText: widget.errorText,
      // a server's refusal can run to several lines at large text
      errorMaxLines: 6,
      helperText: widget.helperText,
      helperMaxLines: 3,
      suffixIcon: IconButton(
        tooltip: context.tr(
          _shown ? 'app.common.hide_password' : 'app.common.show_password',
        ),
        icon: Icon(_shown ? Ti.eyeOff : Ti.eye, size: IconSizes.dense),
        onPressed: () => setState(() => _shown = !_shown),
      ),
    ),
  );
}

/// For `showDatePicker`'s builder: the picker is a dialog with a calendar of its own size, so it keeps it and does not
/// take the width the app's dialogs share.
Widget ownDialogWidth(BuildContext context, Widget? child) => Theme(
  data: Theme.of(context).copyWith(
    dialogTheme: DialogTheme.of(context).copyWith(constraints: ownWidthDialog),
  ),
  child: child!,
);

/// Flutter's own limits for a dialog, for one that lays out its own width.
const BoxConstraints ownWidthDialog = BoxConstraints(minWidth: 280);
