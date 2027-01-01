# ADR-0143: A short page shows a book: the controls over its shelf are one row

- **Status:** Accepted and built (issue #352). Changes the two rows of
  [ADR-0129](ADR-0129-A-Shelfs-Arranging-Buttons-Sit-With-The-Count-And-The-Rail-Says-What-The-List-Does.md) on a short page, and holds
  two of the texts of [ADR-0142](ADR-0142-At-Large-Text-A-Name-Is-Said-Whole-And-A-Word-Is-Not-Broken.md) on a short phone. On a 360x640
  phone with the mini player up, the header, the filters and the count took the whole screen: no book showed, and the add button stood
  on the arranging buttons.

## Decision

1. **Where the room between the page's top and its foot is under 280 dp**, every control over a shelf stands in one row that slides
   sideways under the fade: Filters, sort, group, stack and covers, the count, the lenses, then each filter's own button. With a filter
   on, the count, the chosen filters and Clear all come first. A message or the keyboard does not change which layout is drawn. Where
   the page is so short that the add button would stand on that row, the row ends before it.
2. **A short phone at large text holds two bars' words to 1.34 times normal**, the cap every other top bar has: the header of the
   boards (and of a shelf opened on its own) and the mini player. Its search box says "Search" in place of the board's hint.
3. **Short** is under 700 dp high with text above 1.34 times normal, and under 850 dp high from 1.8 times, where the hint alone ran to
   four lines on a 360x800 phone. At normal text and on a phone of 850 dp or more, nothing in point 2 applies.

## Why not

- **Hide the header on scroll.** The page has to show a book before anyone scrolls.
- **The add button in the top bar on a short page.** It is in reach where it is, and the row ends before it.
- **A shorter hint in the language files.** "Search" is there already, and the board's name stands over the box.
- **Smaller text everywhere.** Only the two bars are held, at the cap the app's other bars have. Books, names and filters keep the size
  the reader chose.

## Consequences

The lenses and each filter's button are a slide away on a short page. Point 1 goes by room and not by text size, so it also applies
to a phone held sideways, and to a 360x640 phone at normal text while the mini player is up. At twice the normal size a 360x640 phone
with the mini player shows the first book's cover; its title needs a slide.
