import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Asks for one line of text in a small dialog. Returns what was typed (trimmed), or null when it was cancelled;
/// the action is not offered while the field is empty.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String? label,
  required String action,
  TextInputType? keyboard,
  TextCapitalization caps = TextCapitalization.none,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextPrompt(
    title: title,
    label: label,
    action: action,
    keyboard: keyboard,
    caps: caps,
    initial: initial,
  ),
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.label,
    required this.action,
    required this.caps,
    this.keyboard,
    this.initial = '',
  });

  final String title, action, initial;
  final String? label;
  final TextInputType? keyboard;
  final TextCapitalization caps;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: widget.keyboard,
        textCapitalization: widget.caps,
        decoration: InputDecoration(labelText: widget.label),
        onChanged: (_) => setState(() {}),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.of(context).pop(v.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: _text.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_text.text.trim()),
          child: Text(widget.action),
        ),
      ],
    );
  }
}
