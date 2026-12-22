# ADR-0088: The Library and the Catalogue have an alphabet rail where the list is in alphabetical order

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 11 December 2026: "All boards need a scrolling rail with alphabet (use only latin alphabet, book names in other scripts will be in one section only). The rail must be responsive and smooth."

**What was decided.**

1. A strip of A to Z and # runs down the trailing edge of the list. A touch or a drag on it takes the list to the first title under that letter, once for each letter crossed, with a letter bubble and a tick of haptic feedback; a plain tap eases there.
2. **One stop, #, holds everything that is not a Latin letter**: digits, other scripts (Bengali, Greek, Chinese). A letter with a mark (É, Ø, Ü) files under its base letter; a leading quote or bracket is skipped.
3. The rail is drawn only when the list is **in alphabetical order**: sorted by title or by author or maker, ungrouped, and long enough (24 rows) to need one. A letter nothing files under is dim and a press goes to the nearest one that has something.
4. The jump is worked out from the row's share of the list, because rows differ in height; it is exact for rows of equal height and a few rows off otherwise. A drag jumps so the list keeps up with the thumb.

**Boards without a rail, and why.** Quotes are in the order they were added and Anthologies in the order the server holds, so a letter would lead nowhere. They get one when they have an alphabetical order to follow.
