import 'package:flutter/material.dart';

/// How anything that deletes or discards is drawn: the theme's error colour. A destructive control is red and asks
/// before it acts (the guideline from the owner, 4 December 2026), so the reader can tell it from a plain action.
ButtonStyle dangerOutlinedStyle(BuildContext context) {
  final error = Theme.of(context).colorScheme.error;
  return OutlinedButton.styleFrom(
    foregroundColor: error,
    side: BorderSide(color: error.withValues(alpha: 0.6)),
  );
}

/// The icon colour for a destructive icon button.
Color dangerColor(BuildContext context) => Theme.of(context).colorScheme.error;

/// A dialog's confirming button when it deletes: filled with the error colour.
ButtonStyle dangerFilledStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: scheme.error,
    foregroundColor: scheme.onError,
  );
}

/// The same for a plain text button that deletes.
ButtonStyle dangerTextStyle(BuildContext context) =>
    TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error);
