# ADR-0129: A shelf's arranging buttons sit with the count, and the A–Z rail says what the list does

- **Status:** Accepted and built. Changes the layout in decision 8 of
  [ADR-0074](ADR-0074-Library-And-Catalogue-Filter-By-Form-State-Era-And-Rating.md) and the stops of
  [ADR-0088](ADR-0088-The-Library-Has-An-Alphabet-Rail-Where-The-List-Is-In-Alphabetical-Order.md). Issue #321, from a review of every
  screen: the controls over a shelf took three rows of three heights and left one card on a small phone, and the rail dropped letters on
  one and put # at the foot while the titles it stood for were at the head.
  On a short page the rows are one: [ADR-0143](ADR-0143-A-Short-Page-Shows-A-Book-Its-Controls-Are-One-Row.md).

## Decision

1. **Two rows of pills, 40 dp each:** the lenses (one line; what a lens means is its tooltip) and the filter dock.
2. **Sort, group, stack and covers are icon buttons at the end of the count's line.** The choice made is in each menu, and in the button's
   tooltip. The group button is filled while the shelf is grouped, as the stack button is while it piles. The filter chips and Clear all
   are under the count, only while a filter is on. Where the count and the buttons do not fit on one line (large text on a small phone),
   the buttons take a line of their own.
3. **A name files by its first letter or digit**, with a Latin letter's accent taken off (`lib/library/filing.dart`). The sort by title or
   maker and the rail use the same function, so a title in quotes is listed where the rail says it is.
4. **# stands where its titles are:** at the head for digits and marks, which sort before A, and at the foot for other scripts, which sort
   after Z. A list with both has both.
5. **A letter that cannot be printed is a dot,** and a drag passes through every letter that has titles. The rail rises as the controls
   scroll away (it holds still while a finger is on it) and stands 4 dp off the screen's edge.
6. **A search of a shelf that finds nothing names the words and the shelf,** and offers what there is: the quotes that match, the other
   shelf (Library or Catalogue) that holds them, or else clearing the search.

## Why not

- **The arranging buttons in the dock's row.** The dock already scrolls sideways; four more buttons would be off the screen.
- **Lenses with their notes, shorter.** Two lines of text do not fit the dock's height at large text.
- **# once, at the head, with the other scripts sorted before A.** It would put a reader's Bengali titles in front of their Latin ones on
  a list sorted A to Z.
- **A search that looks in every shelf at once.** A board shows one kind of thing; the offer names the other and takes the words there.
