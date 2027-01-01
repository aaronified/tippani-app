# ADR-0144: A list of quote cards adds from its top

- **Status:** Accepted and built (issue #357, and part of #410). Applies point 3 of
  [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md) to the boards, and changes
  [ADR-0143](ADR-0143-A-Short-Page-Shows-A-Book-Its-Controls-Are-One-Row.md)'s "Why not" of an add button in the top, for lists of quotes.
  A quote card ends in its own buttons (the heart, and the menu with its neighbours), and the floating button lay on them before any
  scroll.

## Decision

1. **A board that lists quotes has Add in its top**, before the next-board arrow: the Quotes board, and the Library or Catalogue board
   while a tag or a name pressed there has it showing quotes. Nothing floats over the cards.
2. **A list with no quote yet keeps the button at its foot**, where "Add one with the button below." points. A search or a filter that
   finds nothing leaves it in the top.
3. **A shelf of works and Anthologies keep the button at the foot.** Their cards end in a chevron, which is no button of its own: the
   whole card opens.
4. **A board's name too wide for the room between the buttons is drawn smaller**, not broken: "Catalogue" at large text beside Add. At
   large text the empty room that keeps the name in the middle is given up too.

## Why not

- **Move every card's buttons in from the end.** It narrows the names at large text, and the button would still lie over the words.
- **Add on every board in the top.** A shelf has no button under it to free, and the foot is where a thumb reaches.
- **Add in the search box, or among the filters.** The box's hint would be cut, and the row of filters already runs off the edge.

## Consequences

The add button is in a different place on a board of quotes from a board of works. Home is not changed: it has no top bar, and its
button can still lie on a card it shows.
