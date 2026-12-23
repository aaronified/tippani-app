# ADR-0130: The mini player wears the tab bar's surface, and the player holds still

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Refines point 1 of
  [ADR-0081](ADR-0081-The-Mini-Player-Can-Be-Closed-And-Every-Page-Ends-Above-It.md). Comes from the screenshot review in issue #331.

**What was decided.**

1. **The mini player is one of the app's bars.** It has the tab bar's material, edge, shadow and side margins (`FloatingControl`), the
   app's type, and the cover's colour as a faint glow. It had its own plum glass and a typewriter face.
2. **The mini player has no close button; a sideways swipe closes it.** The owner: "close can be a swipe gesture instead of a button.
   when stopped / paused, swipe will dismiss the player. when playing, swipe will initiate a jiggle (normal behaviour that you can copy
   from music player etc) and not dismiss (no toast needed)." Paused, stopped or at an error, a swipe either way carries the card off and
   closes the player as ADR-0081's button did; a short, slow drag springs back. While it plays or buffers, the card gives a little under
   the finger, shakes back into place and nothing is closed. A screen reader is offered "Close the player" as an action on the card,
   only when the book is not playing. The full player keeps its own close button. A button inside the card was tried first: beside the
   slider it left the bar 50 dp short on one side, and the card looked to lean left. The times and the bar now run the card's full width,
   and the cover, the bar's two ends and the last button's ring are each seen 16 dp in from the card's edge.
3. **The page still ends above the player** (ADR-0081, point 6), and its last 16 dp fade there, so a row being scrolled past is not cut
   in a hard line. Passing content behind the player, as it passes behind the tab bar, was not taken: the owner asked for the content to
   scroll till above it.
4. **The full player stays black and is laid out as one column** (two beside each other when wide). The cover takes what the title,
   author and controls leave. Room for the tallest error is kept while the cover still comes out at 120 dp or more beside it, so an
   error moves nothing. Where keeping it would leave less (a short screen at large text), the room is taken only while there is an
   error: the cover shrinks then, and under 40 dp it is left out. The error is written under the author, who stays. When wide, it is
   written under the cover, on the side that does not scroll.
5. **Nothing on the player is drawn smaller than the reader's text size; what does not fit scrolls.** When wide, the right side is
   shown from its foot, so the buttons are on the screen and the title is a drag above them, and it takes more than half the width
   where five buttons need it. Scaling that side down to fit was not taken: at 150% it drew the text and the buttons smaller than at
   100%. On a portrait screen under 720 dp tall the two rows of buttons stop growing at 1.5 times, as the tab bar does
   ([ADR-0127](ADR-0127-Icons-Grow-With-The-Readers-Text-By-The-Same-Factor.md)): at twice the size they left the cover no room.
6. **The lower buttons stand in the columns of the five above them,** and a running sleep timer writes what is left under its moon in
   whole minutes ([ADR-0124](ADR-0124-The-Player-Names-The-Book-And-Closes-From-Its-Own-Row-And-An-Amount-Of-Time-Is-Written-One-Way.md)),
   or "End of chapter".
7. **Every player sheet's title starts at the same edge,** and the settings sheet has one.

**What it costs.** Nothing on the screen says the mini player can be swiped away, and a book that is playing has to be paused first.
Where the room for an error is kept, the cover is a little smaller than it could be when nothing is wrong. On a
small phone at large text an error shrinks the cover or takes its place. Lying down at twice the text size, the title and the chapter
are out of sight until the side is dragged.
