# ADR-0038: Every symbol comes from Tabler Icons

- **Status:** Accepted. The owner, 29 November 2026: "all symbols in the app should come from a single MIT icon pack (check all other symbols, and replace them as well)".

**Decided.** One icon pack draws every symbol the app shows: [Tabler Icons](https://tabler.io/icons), MIT licensed (the licence is in `assets/fonts/tabler/LICENSE`, and the app's acknowledgements list it). The app was already on Tabler through `Ti` (`lib/theme/tabler.dart`); what was left over is now gone: the 43 Flutter Material `Icons.*` in the work page, the player, the mini player and the library, the built-in arrows of dropdowns and expanding rows, the delete mark on filter chips, the six home-screen widget icons, the download notification and Android's media notification (small icon, play, pause, previous, next, jump back and forward, speed, bookmark).

**How.** `tool/tabler_icons.txt` lists the icons by Tabler's names and `tool/gen_tabler.py` cuts the two small fonts (`Tabler.ttf`, `TablerFilled.ttf`) and writes `Ti` from the full set, so adding an icon is one line and a run. Codepoints are Tabler's own and the script was checked to give back today's `tabler.dart` unchanged before anything was added. Native icons are Android vector drawables made from Tabler's SVGs by the same names. A test fails if `Icons.` appears in `lib` again.

**Trade-offs.**
- The player's jump arrows and controls were matched to the Audiobookshelf app's Material glyphs ([ADR-0036](ADR-0036-Listening-Is-Native-And-The-Audiobookshelf-Sign-In-Lives-In-The-Keystore-Vault.md)). They are now Tabler's, in the same places and sizes. The layout still follows that app; the glyph shapes differ a little.
- Android Auto draws its own icons for the meaning a button carries (previous, next), as before; the custom buttons (rewind, forward, bookmark, speed) carry their own Tabler or numeral drawables, white, which the system tints.
- The playback-speed icons ("0.5x" to "3x") are numerals, which no icon pack has: they are Inter Bold (the app's own typeface, SIL OFL) drawn as outlines by `tool/gen_speed_icons.py`, so the speed can be read without opening anything.
- The date picker draws a few arrows and a pen of its own that the app cannot change without replacing the picker. They stay.
- The launcher icon is the app's own speech bubble, not an icon from the pack.
