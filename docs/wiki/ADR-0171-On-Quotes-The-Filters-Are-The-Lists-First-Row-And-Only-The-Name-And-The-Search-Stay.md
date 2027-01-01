# ADR-0171: On Quotes the filters are the list's first row, and only the name and the search stay

- **Status:** Accepted and built. The owner approved it on 1 January 2027, after the second review of the app's screens (finding
  A-08). Refines decision 1 of [ADR-0121](ADR-0121-The-Top-Of-A-Page-Is-One-Floating-Surface-And-The-Boards-Share-One-Search.md), which put
  the Quotes board's filters in the top with the board's name and the search. Tested in widget tests; **not verified on a phone.**

On a phone 360 wide and 640 tall the Quotes board's top held the board's name, the search, the row of filters (Favourites, Tag,
Board, Group by board) and, while words were typed, what they found. It left room for about one quote, and for less at large text.
The owner, December 2026: *"Only the board name slider and search will remain hovering. In quotes, the pills are hovering as
well."* The second sentence reports a fault. ADR-0121 read it as asking for the filters to stay with the name and the search on
Quotes, and a test held them there.

**Decided.**

1. **Over a list of quotes the filters are its first row.** They are drawn as they were, as wide as the top over them, and leave
   with the quotes when the list is scrolled. The board's name and the search stay, as on every board.
2. **While no quote is shown the filters are a row of the top**, where they were: a filter that finds nothing has no list to be
   the first row of, and it has to be in reach to be taken off.
3. **What the search found stays in the top**: the people and tags the words named and "Did you mean", for ADR-0121's reason. A
   correction that scrolls away leaves a list with nothing saying why.
4. **A shelf opened on its own** (`LibraryScreen` outside the boards) does the same: it builds the same rows.

**Why.** The filters are set once and the quotes are read for as long as the reader scrolls; what is used more goes in front.

**Rejected.** Hiding the filters behind one button in the search box: a filter that is on would then show nowhere while the list
is read from its top. A top that folds away as the list is scrolled and comes back on a scroll up: the search would leave with
it, and the search is the one thing every board keeps.

**Consequences.** To change a filter from deep in the list a reader scrolls back to its top. The row moves between the top and
the list when the count of quotes found goes to or from nothing. `test/screens/one_unit_top_test.dart` holds the name and the
search in place and the filters out of the top; `test/library/quotes_filters_scroll_test.dart` holds both rules on a small phone.
