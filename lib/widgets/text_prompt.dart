import 'package:flutter/material.dart';

import '../detail/inline_edit.dart';
import '../l10n/l10n.dart';
import 'app_field.dart';
import 'dialogs.dart';

/// Asks for one line of text in a small dialog. Returns what was typed, or null when it was cancelled.
///
/// It ends in the tick and the cross (ADR-0170): the tick is named [action] and is lit once what is typed can be kept
/// and differs from [initial]. An empty field cannot be kept; [needed] false makes an empty answer one too (it is
/// what puts a built-in name back). Past [maxLength], counted as the server counts, by code point, the field says so
/// and the tick does nothing. What comes back is trimmed unless [trim] is false. [secret] hides what is typed.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String action,
  String? label,
  String initial = '',
  String? hint,
  String? helper,
  int? maxLength,
  Widget? leading,
  TextInputType? keyboard,
  TextCapitalization caps = TextCapitalization.none,
  bool secret = false,
  bool needed = true,
  bool trim = true,
}) => showDialog<String>(
  context: context,
  // the dialog owns its field, so it can close without the field being used after
  builder: (_) => _TextPrompt(
    title: title,
    action: action,
    label: label,
    initial: initial,
    hint: hint,
    helper: helper,
    maxLength: maxLength,
    leading: leading,
    keyboard: keyboard,
    caps: caps,
    secret: secret,
    needed: needed,
    trim: trim,
  ),
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.action,
    required this.label,
    required this.initial,
    required this.hint,
    required this.helper,
    required this.maxLength,
    required this.leading,
    required this.keyboard,
    required this.caps,
    required this.secret,
    required this.needed,
    required this.trim,
  });

  final String title, action, initial;
  final String? label, hint, helper;
  final int? maxLength;

  /// Drawn before the title: what is being named (a colour's own swatch).
  final Widget? leading;
  final TextInputType? keyboard;
  final TextCapitalization caps;
  final bool secret, needed, trim;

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

  String get _value => widget.trim ? _text.text.trim() : _text.text;
  int get _length => _text.text.trim().runes.length;
  bool get _tooLong => widget.maxLength != null && _length > widget.maxLength!;
  bool get _ready =>
      !_tooLong && (!widget.needed || _text.text.trim().isNotEmpty);

  void _done() {
    if (_ready) Navigator.of(context).pop(_value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: widget.leading == null
        ? Text(widget.title)
        : Row(
            spacing: 12,
            children: [
              widget.leading!,
              Expanded(child: Text(widget.title)),
            ],
          ),
    content: widget.secret
        ? PasswordField(
            controller: _text,
            autofocus: true,
            label: widget.label ?? '',
            onSubmitted: (_) => _done(),
          )
        : AppTextField(
            controller: _text,
            autofocus: true,
            keyboardType: widget.keyboard,
            textCapitalization: widget.caps,
            label: widget.label,
            hint: widget.hint,
            helper: widget.helper,
            helperMaxLines: widget.helper == null ? null : 3,
            // past the limit the field says it in words, and the count gives its room to them
            counter: widget.maxLength == null || _tooLong
                ? null
                : '$_length/${widget.maxLength}',
            error: _tooLong
                ? context.tr('app.prefs.at_most_n_letters', {
                    'n': widget.maxLength,
                  })
                : null,
            errorMaxLines: _tooLong ? 3 : null,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _done(),
          ),
    // the pair every edit wears: the tick named for the action and lit once what is typed can be kept and differs
    // from what was there, the cross the way out
    actions: [
      EditKeys(
        label: widget.title,
        saveTip: widget.action,
        discardTip: context.tr('common.action.cancel.label'),
        armed: _ready && _value != widget.initial,
        onSave: _done,
        onDiscard: () => Navigator.of(context).pop(),
      ),
    ],
  );
}
