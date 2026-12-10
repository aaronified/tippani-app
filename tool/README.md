# tool

Scripts the build and the owner run by hand. None of them ships in the app.

- `gen_l10n.dart`: turns the word files in `assets/l10n/` into `lib/l10n/*.g.dart`. Run `dart run tool/gen_l10n.dart` after editing `app.en.txt` or `app.bn.txt`.
- `gen_tabler.py`: cuts the two small icon fonts in `assets/fonts/tabler/` and writes `lib/theme/tabler.dart` (`Ti`) from the full Tabler Icons set (MIT). Run `python tool/gen_tabler.py <folder of the unpacked @tabler/icons-webfont package>`; the version used is 3.51.0. See [ADR-0038](../docs/wiki/ADR-0038-Every-Symbol-Comes-From-Tabler-Icons.md).
- `fix_tabler_bearings.py`: sets each icon's left side bearing to where its outline starts, in the two fonts already in `assets/fonts/tabler/`; needs no Tabler package. `gen_tabler.py` does the same on a fresh cut. Without it every icon is drawn flush left in its box. Checked by `tools/test_icon_fonts.py`.
- `tabler_icons.txt`: the icons the app draws, by Tabler's names (`name`, or `name filled`). Add a line to add an icon.
- `clean_icon.py`: takes the logo's blur and edge jitter out without redrawing it (`python tool/clean_icon.py <logo.png> <out.png>`). It made the launcher icons in `res/mipmap-*/ic_launcher.png` from the old 432 px logo (`ic_launcher_foreground.png` in the 0.14.2 tag).
- `preview/`: a small app entry point for looking at a screen on its own.
- `gen_speed_icons.py`: draws the seven playback-speed icons (`ic_speed_050` to `ic_speed_200`, "0.5x" to "2x") as vector drawables from Inter Bold, for the speed button in Android Auto and the notification. Each icon is scaled to fill its own box, so "1x" and "2x" are as big as the other buttons and the long ones as big as they can be. Run `python tool/gen_speed_icons.py`; the list of speeds is `SpeedSteps` in `ListenMath.kt`.
- `gen_jump_icons.py`: draws the jump-back and jump-forward icons as a ring of about 300 degrees with an open arrowhead and the jump length in Inter Bold in the middle, one for each length the player settings offer (`ic_notif_replay_<n>`, `ic_notif_forward_<n>`, `ic_widget_replay_<n>`, `ic_widget_forward_<n>` for 5, 10, 15, 30, 60, 120 and 300 seconds), and the same ring with no number as the fallback (`ic_notif_replay`, `ic_notif_forward`, `ic_widget_replay`, `ic_widget_forward`). The list of lengths is `ListenPrefs.jumpChoices`; keep the two in step. Needs `fontTools`.
