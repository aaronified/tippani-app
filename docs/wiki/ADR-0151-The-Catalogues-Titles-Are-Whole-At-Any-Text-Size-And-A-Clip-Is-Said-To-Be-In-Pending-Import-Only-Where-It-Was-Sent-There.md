# ADR-0151: The Catalogue's titles are whole at any text size, and a clip is said to be in Pending import only where it was sent there

- **Status:** Accepted and built (issues #357, #413 and the leftovers beside them; the owner approved changing the tests that held the
  old behaviour). **Not verified on a phone.** Changes item 1 of
  [ADR-0142](ADR-0142-At-Large-Text-A-Name-Is-Said-Whole-And-A-Word-Is-Not-Broken.md) for the titles of the shelves.

## Decision

1. **A title on a shelf takes the lines it needs at any text size**: on a work's card, under a cover on the wall, and on a pile of a
   series, as a row and as a cover. ADR-0142 cut it at two lines at normal size. The maker's line under it is drawn as before, and so
   are the other places ADR-0142 names.
2. **A clip already added whose quote cannot be found says "Already added. Its quote is no longer in your annotations."** It says
   "Already in Pending import" only where the phone still holds the entry an older app kept when it sent that clip there
   ([ADR-0057](ADR-0057-A-Bookmark-Quote-Keeps-Its-Audio-Time-On-The-Phone-And-Plays-From-Here.md), and
   [ADR-0113](ADR-0113-A-Bookmark-Is-Added-To-The-Annotations-On-The-Phone-And-Tuned-Again-From-Its-Quote.md) item 6). Where the
   library cannot be read, nothing is said of the quote.
3. **A new bookmark's default note is the date as the app writes dates**, "28 November 2026, 14:05". A press from the notification or
   a widget, which the Dart app does not see first, writes the same shape with the month in English. (The month there was changed to
   the app's language by [ADR-0152](ADR-0152-The-Native-Side-Is-Handed-The-Month-Names-And-The-Portions-Listen-Gives-A-Lines-End-Its-Room.md).)

## Why not

- **The whole title only on the list.** The wall of covers is the same shelf, and a cut title there reads the same as a short one.
- **One neutral line for every added clip.** A clip that really does wait in Pending import would lose the one line that says where.
- **The month in the app's language from a widget's press.** The native side has no word table; the note is stored text the reader
  can edit.

## Consequences

A shelf with long titles is a little longer to scroll, and covers on a wall end at different heights. A clip an older app sent to
Pending import, and that was discarded there, is still said to be in Pending import until the phone forgets its entry (120 days).
Bookmarks already made keep the note they have.
