/// THE APP'S SWITCHES, TICK BOXES AND RADIOS, built here and nowhere else (ADR-0158). What a screen needs that one
/// lacks is a parameter. `test/widgets/one_template_test.dart` fails on a raw one anywhere else.
library;

import 'package:flutter/material.dart';

/// A row of a list or a form that is on or off.
class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({
    super.key,
    this.controlKey,
    required this.title,
    this.subtitle,
    this.secondary,
    required this.value,
    required this.onChanged,
    this.contentPadding,
  });

  /// The key of the row itself.
  final Key? controlKey;
  final Widget title;
  final Widget? subtitle, secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Zero inside a card or a dialog that has its own margins.
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    key: controlKey,
    title: title,
    subtitle: subtitle,
    secondary: secondary,
    value: value,
    onChanged: onChanged,
    contentPadding: contentPadding,
  );
}

/// A switch on its own, beside words that are not its row's.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) =>
      Switch(value: value, onChanged: onChanged);
}

/// A tick box on its own, at the head or end of a row that does more than hold it.
class AppCheckBox extends StatelessWidget {
  const AppCheckBox({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => Checkbox(
    value: value,
    onChanged: onChanged,
    visualDensity: compact ? VisualDensity.compact : null,
  );
}

/// A row that is ticked, with its box at the start.
class AppCheckRow extends StatelessWidget {
  const AppCheckRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.contentPadding,
  });

  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool?>? onChanged;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    controlAffinity: ListTileControlAffinity.leading,
    title: title,
    subtitle: subtitle,
    value: value,
    onChanged: onChanged,
    contentPadding: contentPadding,
  );
}

/// One of a few, as a row. It stands inside a [RadioGroup], which holds which one is chosen.
class AppRadioRow<T> extends StatelessWidget {
  const AppRadioRow({
    super.key,
    required this.value,
    required this.title,
    this.subtitle,
    this.contentPadding,
    this.dense,
    this.trailing = false,
  });

  final T value;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  final bool? dense;

  /// The radio at the end of the row, where the row starts with something of its own (a face).
  final bool trailing;

  @override
  Widget build(BuildContext context) => RadioListTile<T>(
    controlAffinity: trailing ? ListTileControlAffinity.trailing : null,
    value: value,
    title: title,
    subtitle: subtitle,
    contentPadding: contentPadding,
    dense: dense,
  );
}
