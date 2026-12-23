# ADR-0118: Raised surfaces cast one shadow, and sideways rows fade where they have more

- **Status:** Accepted and built. The owner, 17 December 2026, over a screenshot of the Library's top bar (the filter row cut off hard at the
  right edge, the pills and search field flat): *"All raised surfaces should have drop shadows. And all side scrolled pills should be
  edgemasked."* The edge fade copies the server's web app (aaronified/tippani: `useEdgeScroll` and `Scroller` in `web/frontend/src/ui.jsx`,
  the `[data-scroll-x]` rules in `src/index.css`).

## Decision

1. **A raised surface is one of three lifts** (`Lift` in `lib/theme/elevation.dart`), and its shadow comes from `Elevation` and nowhere else:
   - **raised**: a surface with its own fill and edge that sits on the page or on a card: a card (`SurfaceCard`, `DetailCard`, any `Card`),
     a chip or pill (Material chips, the person pills, the filter buttons and lenses, the shelf pill, the sort pill), the page's search bar,
     a filled button, a tile (the person tiles, the stats rows, the quote screen's action tiles, a quiz answer), the slider's thumb;
   - **floating**: the tab bar, the mini-player, the add button, a snack bar (raised since
     [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md)), a bar pinned to the bottom (staging, checks);
   - **overlay**: a dialog, a sheet, a menu, a popup (the anchored popup, the filter dropdown, the search suggestions, the combo list), the tour.

   **Flat** is a row inside a card, an outlined or text button, an outline chip with nothing in it, a label such as a quote's tags, a well
   (a field inside a dialog or sheet, the share preview's stage), a divider, and a bar that is the page's own top (superseded by
     [ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md): the top bar is not a surface, and its controls float).
2. **Two models, one table.** What Material draws (cards, chips, dialogs, menus, sheets, the add button, a `Material` pill) takes
   `Elevation.level` and `Elevation.shadow`, through `buildTheme` or at the `Material` itself. What the app draws itself (a textured card,
   the tab bar, the mini-player, the share panels, the search bar) takes `Elevation.boxShadows`, through `Raised` or a `BoxDecoration`. No
   screen types a shadow of its own.
3. **Dark goes deeper.** A black shadow on a near-black page vanishes at the alpha that is gentle on a white one, so the levels are raised 1.5,
   floating 6, overlay 8 in light and 3, 8, 12 in dark, and the box shadows are black at 8 to 22% in light and 35 to 60% in dark.
4. **Every row that scrolls sideways is an `EdgeFadeRow` or sits in an `EdgeFade`**, and fades as the server's rows do: measured, so a row
   that fits wears no fade; on the side or sides it can still scroll toward, coming and going as it is scrolled; 26 logical pixels wide (the
   server's `EDGE_FADE_X`), a straight ramp to transparent on the content's own edge; and by which way the row runs, so a right-to-left row's
   start is its right edge (the server compares distance travelled for the same reason). `edge_fade_rule_test.dart` fails on a bare sideways
   scroller; the one exception is a title that drifts along under its own fade (`abs_look.dart`).
5. **A row of raised pills leaves room for their shadows** (`Elevation.room`, inside the scroller), since a scroller clips to its own box. A
   Material chip keeps a thumb's height round itself and needs none.
6. **The button at the fade** is the existing one: the Library's Filters button leads its row and opens the full set. No new buttons.

## Why

A shadow typed per screen is how one card floated while the same card on the next screen sat flat; a fade that was always on (the work
page's quote toolbar had one) promised more over a row that fitted, and a row with no fade (the Library's filter buttons) looked like it
ended at the screen's edge.

## Differences from the server that remain

- **No press-and-drag.** The web adds it because a mouse has no sideways gesture; a phone's finger does.
- **The downward fade is not touched here.** The web's is `1.6em`, one line at any type size; the app's sheets fade by a share of their
  height (`DetailFrame`), and the quote's context screen by 56 pixels. That is a separate decision.
- **No print rule.** The app does not print.
