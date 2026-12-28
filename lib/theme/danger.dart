import 'package:flutter/material.dart';

/// How light the danger red may be on a dark theme. Material's dark error is its tone 80, a pale salmon, and over
/// Tippani's red seed (or any warm one) the accent is a pale salmon too: a delete beside a save read as the same colour.
/// Holding the red at this lightness keeps it a red (Material's own tone 60, near enough) that still reads on a dark
/// surface.
const double _darkDangerLightness = 0.64;

/// [scheme] with its error colour made the danger red: unchanged on a light theme, where Material's error is already a
/// red apart from any accent; on a dark one, the same hue held darker and fuller so it cannot be mistaken for the
/// accent. Applied once, in the theme, so every `colorScheme.error` in the app (the helpers below, error text, a
/// field's error border) is the same red.
ColorScheme withDanger(ColorScheme scheme) {
  if (scheme.brightness == Brightness.light) return scheme;
  final hsl = HSLColor.fromColor(scheme.error);
  if (hsl.lightness <= _darkDangerLightness) return scheme;
  final red = hsl
      .withLightness(_darkDangerLightness)
      .withSaturation(1)
      .toColor();
  return scheme.copyWith(error: red, onError: Colors.black);
}

/// How anything that deletes or discards is drawn: the theme's error colour. A destructive control is red and asks
/// before it acts (the guideline from the owner, 4 December 2026), so the reader can tell it from a plain action.
/// Red is for that and for a problem; a routine state (a finished download, a count of things waiting) is not red.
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

/// A row of a list that deletes or undoes something (unpairing, forgetting a server): its glyph and its words in the
/// danger red, so it does not read as one more setting.
ListTile dangerListTile(
  BuildContext context, {
  Key? key,
  required IconData icon,
  required String title,
  String? subtitle,
  Widget? trailing,
  required VoidCallback onTap,
}) {
  final red = dangerColor(context);
  return ListTile(
    key: key,
    leading: Icon(icon, color: red),
    title: Text(title, style: TextStyle(color: red)),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: trailing,
    onTap: onTap,
  );
}
