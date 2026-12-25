# ADR-0142: At large text a name is said whole and a word is not broken

- **Status:** Accepted and built (issue #346). The shelves' titles are whole at normal size too since
  [ADR-0151](ADR-0151-The-Catalogues-Titles-Are-Whole-At-Any-Text-Size-And-A-Clip-Is-Said-To-Be-In-Pending-Import-Only-Where-It-Was-Sent-There.md).

**Decided.** "Large text" is any text size above normal. At normal size the shelf is drawn as before.

1. **A name the reader is there to read takes the lines it needs**: a title and its maker on a shelf card, on the wall of covers, on a
   pile of a series, and in a quote card's header. It ends in "…" after a set number of lines only at normal size.
2. **A search box's hint takes the lines it needs** too, and the search pill in a bar grows with it. A bar holds its own text to 1.34
   times normal, so the pill is measured at that.
3. **A shelf card puts its words under its cover** where the column beside it would be too narrow for them (`ShelfRow`), so a tag such as
   "No quotes yet" stays on one line.
4. **The wall of covers draws fewer columns** where a cover would be narrower than its words need, and the size slider offers only the
   sizes that fit. Two columns is the fewest.
5. **Every segmented button is a `FittingSegments`.** Where the words do not fit their segments it drops the icons and the tick, then
   takes less padding, then breaks a label between its words (with squarer corners, so a tall pill's round ends cut no
   letter), and past that keeps the words whole and scrolls sideways under the fade,
   opening on the chosen one. This holds at every text size: at normal size on a narrow phone it drops the tick from the dictionary's
   tabs, where "Dictionary" was broken beside it.

**Why.** A cut title and a short title look alike, and a word broken in two ("Audi / o") is read as two words. The reader asked for the
larger text, so the room is found by the layout.

**Why not.**

- **Smaller text where it does not fit.** It undoes the size the reader chose.
- **A dropdown for a choice that does not fit.** It hides the other choices behind a press.

**Consequences.** A shelf of large text is longer to scroll. A word wider than the whole column is still broken, as the name of a board
in Boards' heading is at twice the size on a narrow phone. Maintenance lists (People and characters, Details and duplicates) already
wrapped and are as they were.
