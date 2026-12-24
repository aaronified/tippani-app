# ADR-0128: The add button is a small round one, and a list with row menus adds from its top bar

- **Status:** Accepted and built; decision 4's worded button on Pending import is superseded by
  [ADR-0133](ADR-0133-Pending-Imports-Bars-Stand-Under-The-List-And-A-Long-Sheets-Answers-Stay-At-Its-Foot.md), and the last "Why not" (the
  page holding still under a message) by
  [ADR-0141](ADR-0141-A-Message-Stands-Above-The-Mini-Player-The-Page-Ends-Above-It-And-One-With-A-Button-Goes-In-Time.md). Supersedes decision 5 of
  [ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md) as far as the
  button's shape goes (its shadow stands), and the message bar's lift in
  [ADR-0118](ADR-0118-Raised-Surfaces-Cast-One-Shadow-And-Sideways-Rows-Fade-Where-They-Have-More.md). Issue #319, from a review of every
  screen: the add button lay over Home's words and over the rows' own menus, and with the mini player up it hid Review on the waiting imports.

## Decision

1. **The floating button is a small round one with its glyph alone** (`FloatingButton`): 40 dp, grown with the reader's text, on a 48 dp
   box to press. Its words ("Add a quote", "Add a book") are its tooltip and what a screen reader says.
2. **It stands in the page's margin** (`FloatingButton.location`), not 16 dp in from the edge, so it stays clear of a card's own button at
   the end of a row. For the same reason Review goes under the words at their start where large text moves it down.
3. **A list whose rows carry buttons at their end has Add in its top bar**: Users, Library folders, Tags, Manage boards, and Characters. A
   button at the foot's end, however small, lies on whichever row's menu is under it.
4. **The words stay on the button** (`FloatingButton.worded`) where they say what is about to happen (Approve all pending, with its count;
   Apply, with its count) and where the button stands in the page itself (Listen on a work page).
5. **The message bar takes the raised shadow**, with 16 dp of margin under it. Flutter cuts a message bar's shadow at the edge of its margin,
   so the floating shadow ended in a straight grey edge 10 dp under the message.

## Why not

- **A button that shrinks as the page scrolls.** The covering was at rest, before any scroll.
- **A round button only while the mini player is up.** The words it covered were covered without the player too.
- **The floating shadow with a margin wide enough for it.** It takes about 30 dp, which lifts every message further over the page.
- **Pushing the page up while a message shows.** A message goes by itself or is swiped away; the page moving under the reader's thumb for it
  is worse than the wait.
