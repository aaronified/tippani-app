# ADR-0149: A phone on its side puts the player beside the tabs, and a row stacks rather than split a word

- **Status:** Accepted and built (issues #410, #408 and #414). Changes the player's place of
  [ADR-0130](ADR-0130-The-Mini-Player-Wears-The-Tab-Bars-Surface-And-The-Player-Holds-Still.md) on a phone held sideways, and the last line of
  [ADR-0142](ADR-0142-At-Large-Text-A-Name-Is-Said-Whole-And-A-Word-Is-Not-Broken.md) about maintenance lists. At 640 by 360 with something
  playing, the player, the tabs and the board's name over its search took the screen: no book showed and some boards overflowed.

## Decision

1. **A phone is on its side** where the window is wider than it is high, under 480 dp high and at least 560 dp wide.
2. **There, the mini player stands beside the tabs**, each with half of the foot. It drops its two times and keeps the progress line,
   the title and the transport on one line. Upright, it lies over the tabs as before.
3. **There, a board's name and arrows share a row with its search box.**
4. **Home's search box ends before the add button** on a phone held sideways, and on a short phone at large text, where it asks "Search".
5. **A row of People and characters or of Details and duplicates puts its picture and its button above the words** where large text
   would split a word of the name in the column between them, as a shelf card puts its words under its cover.

## Why not

- **Hide the player until the page is scrolled back.** Pause has to be a press away while something plays.
- **A thinner player over the tabs.** Two bars stacked over one another still take the page a short screen has.
- **Give the player more than half.** The tabs then drop their names.
- **Smaller text in the rows.** It undoes the size the reader chose.

## Consequences

Sideways, a long title in the player runs past sooner, and the times are on the player's screen only. A word wider than the whole
row is still split.
