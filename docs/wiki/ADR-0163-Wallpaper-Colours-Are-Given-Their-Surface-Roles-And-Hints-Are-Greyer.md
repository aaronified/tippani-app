# ADR-0163: Wallpaper colours are given their surface roles, and hints are greyer

- **Status:** Accepted and built. Tested in widget tests; **not verified on a phone.**

The owner, over the Status pop-up: *"this status popup is devoid of borders, and look out of place in the app."* And over Edit quote: *"The
hint text and the actual text look almost similar across the app. Make hints a bit grey-er."*

The first was not the pop-up's own doing. `dynamic_color` 1.8.1 builds a `ColorScheme` from the wallpaper without the surface-container
roles, and Flutter answers each missing one with `surface`. With wallpaper colours on, every card, field well and sheet was painted in the
page's own colour, and in dark their shadows cannot be seen. Screenshots and tests use a seeded scheme, which has the roles, so none showed it.

**Decided.**

1. **The missing roles are stepped from the page towards its ink** (`ThemeChoice.withSurfaces`), about as far apart as Material 3's tones. A
   scheme that has them is left as it is, so a later package that fills them wins.
2. **A sheet wears a hairline** of `outlineVariant`, as the floating bars do.
3. **A hint, and a label resting in an empty field, are grey** between `outline` and `onSurfaceVariant`. A label that has risen keeps
   `onSurfaceVariant`.
4. **A sheet with a text field stands above the keyboard** through one widget, `AboveKeyboard`; a dialog's fields scroll in `DialogFields`.
5. **On the Audiobookshelf and Grimmory screens a press that waits on the server spins and says so** (Connect, Sign in, Disconnect, Sync now,
   Turn off, Dismiss) through `BusyButton`. It stays ungreyed, as [ADR-0041](ADR-0041-List-Actions-Never-Lock-The-Screen.md) asks.

**Rejected.** Taking the roles from a scheme seeded with the wallpaper's accent: its greys take the accent's tint, and the wallpaper's own page
colour can be another hue.
