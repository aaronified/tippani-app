# ADR-0083: The jump buttons are a ring with the jump in seconds inside

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a head unit**: Android Auto is not available on the build machine, so the owner checks it in the car after the release. The owner, 10 December 2026: "The rewind and forward buttons still look odd (show me options)." Shown six drawings (a ring with the seconds inside, a short arc with a solid head, a hook arrow, double chevrons, an arrow to a bar, and the arc then in the app), they chose: "Jump icon: option 2. The number should change based on the rewind and forward seconds set in settings."

**What was decided.**

1. The jump back and jump forward buttons (the notification, Android Auto and the home-screen widget) are a ring of about 300 degrees with a gap at the top, an open arrowhead at the gap, and the jump in seconds in the middle. Back runs counter-clockwise and forward is the mirror image; the digits are not mirrored.
2. The number is the length set for that button in the player settings, back and forward each their own. One picture is drawn for each length the settings offer (5, 10, 15, 30, 60, 120 and 300 seconds, `ListenPrefs.jumpChoices`), by `tool/gen_jump_icons.py`, from Inter Bold outlines because a vector drawable holds no text. The files are `ic_notif_replay_<n>`, `ic_notif_forward_<n>`, `ic_widget_replay_<n>` and `ic_widget_forward_<n>`.
3. **The digits.** One digit and two digits are 6.8 units tall in the 24-unit icon (about 6.8 dp at the usual size), set 12 percent narrower than Inter draws them. Three digits (120, 300) are set smaller so they stay inside the ring: 5.9 and 5.1 units tall.
4. **A length that is not on the list** gets the ring with no number (`ic_notif_replay`, `ic_notif_forward`, `ic_widget_replay`, `ic_widget_forward`), never the picture of a nearby length: a button that says 30 and jumps 25 is wrong. The settings screen offers only the seven, so this is a setting kept from another version or edited by hand.
5. **It follows the setting.** The buttons are rebuilt when the settings change (`ListenEngine.setSettings` already calls `onButtonsChanged` while the player runs), and the widget draws its jump buttons from the stored setting each time it refreshes, which the settings push already triggers. Android Auto's own idea of the button (the "meaning" Media3 passes) follows the length too: Media3 has its own for 5, 10, 15 and 30 seconds and a plain one for the rest.
6. `JumpIcons` (pure, tested) chooses the picture, and a test reads `jumpChoices` from the Dart file so the two lists cannot drift apart.

**What it costs.** Thirty-two small drawables instead of four. The three-digit numbers are small on a 24 dp button.

**Not verified.** How the number looks on the real Android Auto screen and the lock screen, and that Android Auto's small player uses the custom picture and not its own for a jump (ADR-0080 found it reads the custom action's own icon).

**It changes** [ADR-0080](ADR-0080-Android-Autos-Small-Player-Gets-Rewind-And-Bookmark-And-A-Poster-And-The-Speed-And-Jump-Icons-Are-Redrawn.md) (the 250-degree arc with no number).
