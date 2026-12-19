import 'package:flutter/material.dart';

/// The green the app already draws "remembered" in (Stats), as the seed of a small scheme of its own.
const successSeed = Color(0xFF6BAA75);

final _schemes = <Brightness, ColorScheme>{};

/// How anything that was right is drawn: a green scheme in the theme's brightness, beside [ColorScheme.error] for
/// what was wrong. The theme's own primary cannot say "right": seeded from a red or a pink, its container is the same
/// pink as the error container, so a right and a wrong answer looked alike.
ColorScheme successScheme(BuildContext context) {
  final b = Theme.of(context).brightness;
  return _schemes[b] ??= ColorScheme.fromSeed(
    seedColor: successSeed,
    brightness: b,
  );
}
