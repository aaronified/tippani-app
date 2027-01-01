# ADR-0121: The top of a page is one floating surface, and the boards share one search

- **Status:** Accepted and built. Refined by [ADR-0171](ADR-0171-On-Quotes-The-Filters-Are-The-Lists-First-Row-And-Only-The-Name-And-The-Search-Stay.md):
  over a list of quotes the filters are the list's first row and scroll away with it. Supersedes decision 1 of [ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md),
  where a bar's back button, title, actions and tab row each floated on a `FloatingControl` pill of its own, and the part of decision 3 that
  floated the shelf's search and filters on a top of their own under the boards' header. The rest of ADR-0119 stands: the bar is not a slab,
  the page runs under it, `TopEdgeShadow` falls from the top of the screen, `PageHead` is the one inset, every add button is a
  `FloatingButton`. The owner, December 2026: *"the top looks bad and inconsistent"*, in five points: the search should always be there (the
  Anthologies board had none); only the board's name and the search hover, and on Quotes the filters as well; the search is not swiped with
  the boards, it is constant; the top's edge shadow is not nearly as strong as the bottom's; and every top bar is one unit, not a slider and a
  search apart.

## Decision

1. **Everything a top holds is one surface: `TopBarUnit`** (`lib/theme/top_bar.dart`), one `FloatingControl` in the tab bar's dress, as wide
   as the page less 8 pixels a side, its rows stacked in it. Two tops that look the same are the same widget.
   - `ShellAppBar` puts `ShellBarRow` (the way back, the title, the actions with the server's link) and its `bottom` (a `TabBar`, or a search
     and tabs) in one `TopBarUnit`. A bottom draws no surface of its own; the Checks, Metadata and People screens' tab rows lost theirs.
   - The Boards tab's header is one `TopBarUnit`: the board's name with its arrows, dots and sync mark, then the search, then what the board
     on screen adds (`BoardTopPart.under`): on Quotes the filters, on any board the people and tags the words named, "Did you mean", and while
     selecting, the selection's bar (which no longer opens as a second bar under the header).
   - A shelf shown on its own (`LibraryScreen` outside the boards) builds the same unit: its `ShellBarRow`, the same `TopBarSearch`, the same rows.
2. **The boards share one search, and it does not swipe.** The box belongs to `BoardsTab`, above the pager; the pages move under it. Each board
   says what it adds through a `BoardTopSlot`: the box's hint, its suggestions, its search key, a button at its end (the shelves' Share) and
   its rows. The words search whichever board is showing, and a board swiped to is already searched by them. Library, Catalogue and Quotes
   read the words as they always did (tokens, typo correction, people and tag hits). **Anthologies has the box too** and shows the
   anthologies whose names hold its free words; `tag:`, `by:` and `in:` name quotes and works, which no anthology's name answers, so it leaves
   them out.
3. **Only the top floats.** The note of anthology changes waiting for the server, which floated over the list, is the list's first row.
4. **The page falls off under the top as hard as under the tabs.** `FadeUnderTheBar` masks the page out under the top's foot by the measure
   the tabs use, `Elevation.edgeEase` (16 pixels): whole 16 below the foot, half at it, gone 16 above it. Only the outermost top fades, as only
   it casts the shadow. Measured in rendered pixels on the review gallery's Library board, scrolled, 412x860: before, the page beside and
   between the floating pills was drawn at full strength and was back at full strength 10 to 13 pixels under the search's foot, while at the
   foot it is gone 25 to 30 pixels above the tab bar; after, it is gone at the unit's foot and back over about 28 pixels, the same in light
   and dark.

## Why not

- **Keep the pills and add the shadow's strength.** A darker gradient over a page that shows between three pills is still three pills; the
  owner's fifth point is that the top is one thing.
- **A search per board, kept in step.** Three boxes copying each other's words still slide sideways with their pages, which is the third
  point, and the hint, the cursor and the keyboard would jump at every swipe.
- **The people and tag hits and "Did you mean" scrolling with the list.** They are what the box found, and read with it; a correction that
  scrolls away leaves a list nobody asked for with nothing saying why.
