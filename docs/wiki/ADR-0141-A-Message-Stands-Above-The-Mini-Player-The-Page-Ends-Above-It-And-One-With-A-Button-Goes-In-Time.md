# ADR-0141: A message stands above the mini player, the page ends above it, and one with a button goes in time

- **Status:** Accepted and built (issue #344). Supersedes the last "Why not" of
  [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md): the page now moves for a
  message.

**Decided.**

1. **A message stands above the mini player**, which stays where it is. Play and the two jumps are pressed while a message shows.
2. **A page ends above the message**, as it ends above the mini player
   ([ADR-0081](ADR-0081-The-Mini-Player-Can-Be-Closed-And-Every-Page-Ends-Above-It.md)): the add button rises with the page, a list
   already at its end comes up with it, and both go back when the message goes. A list anywhere else does not move.
3. **A message with a button goes by itself after ten seconds** at the least; one that asks for longer keeps its own time. Flutter keeps
   such a message until it is dismissed unless it is told otherwise. Ten seconds is the long end of what Material advises for a message
   bar, against four for a message with nothing to press.
4. **With a screen reader on, a message with a button stays** until it is pressed or swiped away
   (`MediaQueryData.accessibleNavigation`). Flutter's own timer no longer looks at this, so the app does.
5. **Both timings are set in one place**: `AppMessenger` (`lib/widgets/message_bar.dart`), the app's `ScaffoldMessenger`, so a new message
   with a button needs nothing of its own. The room a message takes is told to the pages from there too.

**Why the page moves.** A message lay over the last row of a short list, over the add button and over the foot of a work's sheet. It goes
by itself, but for those seconds the thing under it cannot be pressed, and with a screen reader on it stays.

**Why not.**

- **The message above the add button.** It would sit a third of the way up a small screen, and would still lie over the last row.
- **Room kept for a message at all times.** Every page would end early for something that is rarely there.
- **`persist: false` at the six places that build a message with a button.** The seventh would be written without it.

**Consequences.** A page with its own `Scaffold` and neither `UnderTheBar` nor `DetailFrame` puts its body in `AboveTheMessage`, or a
message lies over its foot. The quiz, the picture adjuster, the image viewer and the full player are wrapped since issue #406, and the
player's bookmarks sheet keeps its own messenger, so that what it says is drawn over the sheet. Android's "time to take action" setting is not
exposed by Flutter, so it does not lengthen the ten seconds.
