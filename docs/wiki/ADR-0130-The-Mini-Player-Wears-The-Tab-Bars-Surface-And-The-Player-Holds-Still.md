# ADR-0130: The mini player wears the tab bar's surface, and the player holds still

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Refines point 1 of
  [ADR-0081](ADR-0081-The-Mini-Player-Can-Be-Closed-And-Every-Page-Ends-Above-It.md). Comes from the screenshot review in issue #331.

**What was decided.**

1. **The mini player is one of the app's bars.** It has the tab bar's material, edge, shadow and side margins (`FloatingControl`), the
   app's type, and the cover's colour as a faint glow. It had its own plum glass and a typewriter face.
2. **The close button is inside the card,** beside the slider. ADR-0081 put a small round × across the card's top edge. It still has its
   label for a screen reader and the same press area of at least 44 by 40 dp.
3. **The page still ends above the player** (ADR-0081, point 6), and its last 16 dp fade there, so a row being scrolled past is not cut
   in a hard line. Passing content behind the player, as it passes behind the tab bar, was not taken: the owner asked for the content to
   scroll till above it.
4. **The full player stays black and is laid out as one column** (two beside each other when wide). The cover takes what the title,
   author, room for an error and the controls leave, so an error moves nothing. The error is written under the author, who stays.
5. **On a screen under 720 dp tall the two rows of buttons stop growing at 1.5 times,** as the tab bar does
   ([ADR-0127](ADR-0127-Icons-Grow-With-The-Readers-Text-By-The-Same-Factor.md)). At twice the size they left the cover no room and ran
   into each other. All other text on the player keeps growing.
6. **The lower buttons stand in the columns of the five above them,** and a running sleep timer writes what is left under its moon in
   whole minutes ([ADR-0124](ADR-0124-The-Player-Names-The-Book-And-Closes-From-Its-Own-Row-And-An-Amount-Of-Time-Is-Written-One-Way.md)),
   or "End of chapter".
7. **Every player sheet's title starts at the same edge,** and the settings sheet has one.

**What it costs.** The cover is a little smaller than it was when nothing is wrong, because the room for an error is kept.
