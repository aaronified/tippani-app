# ADR-0119: The top bar floats over the page as Lexodle's does, and every add button stands on the floating shadow

- **Status:** Accepted and built; decision 1's separate pills, and the shelf's search floating on a top of its own, superseded by
  [ADR-0121](ADR-0121-The-Top-Of-A-Page-Is-One-Floating-Surface-And-The-Boards-Share-One-Search.md); the extended button of decision 5 superseded by
  [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md). Supersedes the last clause of ADR-0118's "Flat" list, *"and a bar that is the page's own top"*; the rest of
  ADR-0118 stands. The owner, December 2026: *"not all raised surfaces have shadows (like the add book button). And the top bar is behaving
  how the bottom bar was behaving before being fixed. Check how Lexodle's top bar works (in terms of shadows and transparency). That's what we
  need."* Lexodle is aaronified/lexodle, read and not changed: `TopBar`, `UnderTopBar`, `topBarInset` and `topBarShadow` in `app/lib`.

## What Lexodle does

- Its `TopBar` has **no background**. Its controls (a pill and a cog) float on a shadow of their own.
- A **shadow falls from the top of the screen**: a 110 pixel gradient of black, 34% in light and 88% in dark at the top edge, 45% of that at
  0.45 of the way down, clear at the foot. It darkens whatever scrolls up under the controls, so they read against any row.
- **The page runs under the bar.** `UnderTopBar` stacks the bar over the list, and the list starts at `topBarInset`, so its first row is clear
  of the controls at rest and passes under them when it scrolls.
- The pages sit inside a `SafeArea`, so **nothing is drawn behind the clock**; the strip under the status bar is the page's background, with
  the shadow over it.
- The tab bar at the foot floats the same way, so the top and the foot are one pair.

## Decision

1. **The top bar is not a surface.** `ShellAppBar` is transparent and does not clip. Its back button, its title, its actions (one pill for
   all of them) and a tab row under it are each a `FloatingControl`: the "shell" material the tab bar is made of, the tab bar's hairline, and
   the `Lift.floating` shadow. There are still three lifts; the top bar's controls take the floating one, as the tab bar does.
2. **The shadow from the top edge** is `TopEdgeShadow`, drawn from `Elevation.topEdge` with Lexodle's alphas and stops. It reaches 36 pixels
   (`Elevation.topEdgeReach`) past the foot of the bar, and at least 72 (`topEdgeLeast`) below the status bar where a tab has no bar. It is
   drawn once: a top nested under another top (the shelf under the boards' pager) does not darken the same rows twice.
3. **The page runs under the bar, through one inset.** A screen with a `ShellAppBar` sets `extendBodyBehindAppBar` and builds its body in
   `UnderTheBar`; a tab whose top is its own (Home, the boards, the shelf's search and filters) puts it over the page with `UnderTopBar`, which
   lays the top out first and tells the page how tall it came out in the same pass. A list starts at `PageHead.of(context)`, the bar's foot
   and 12 pixels of air: the top's twin of `PageFoot`, and no screen types a number of its own.
4. **Nothing scrolls up behind the status bar.** `UnderTheStatusBar` cuts the page at the status bar's foot, as Lexodle's `SafeArea` does;
   the status bar's icons follow the theme (`statusBarStyle`), dark on light and light on dark.
5. **Every add button is a `FloatingButton`**: Material's extended button with its own elevation set to nothing, standing on the
   `Lift.floating` box shadow and the hairline the tab bar wears. Material's shadow was black on near-black in dark and could not be seen.
   `floating_button_rule_test.dart` fails on a `FloatingActionButton` anywhere else.
6. **Pages that do not scroll as one list** (a form that scrolls inside a part of itself, a screen whose tabs are read by a state's own
   context) keep their body under the bar with `UnderTheBar.padded`: their controls still float and the shadow still falls, but nothing runs
   under them.

## The other raised surfaces found without a shadow

The bookmark portion screen's "Filed under" card and its two time steppers were `Card`s with their elevation set to 0. The statistics
screen's count tiles, the quiz's person pills and the audiobook format chips on a work page were boxes the app draws with no shadow. Each now
takes the raised shadow from `Elevation`. The metadata and people consoles' search fields had their elevation turned off; it is back on.
Status labels ("Connected", a speech model's state) and the heat map's cells are labels, which ADR-0118 keeps flat.

## Why not

- **A solid bar that tints as the page scrolls under it** (Material's scrolled-under colour). It is what the tab bar did before it was fixed:
  a slab across the screen that says nothing about what is under it, and the owner asked for Lexodle's.
- **Padding each list by the bar's height by hand.** That is how the foot of the page went wrong before `PageFoot`. A bar that carries a
  search field and a row of filters is as tall as its text size makes it, so only a measured inset is right at every size.
- **Drawing the page behind the clock as well.** Lexodle does not, and a line of text behind the time is read as part of it.
