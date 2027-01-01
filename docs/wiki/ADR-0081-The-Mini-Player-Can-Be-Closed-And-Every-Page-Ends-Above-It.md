# ADR-0081: The mini player can be closed, and every page ends above it

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone** (see the last paragraph). The owner, 10 December 2026: "Two things to add in the app. 1. A way to close the mini player. 2. The app content should scroll till above the mini player when it is active." Point 1 is superseded by [ADR-0130](ADR-0130-The-Mini-Player-Wears-The-Tab-Bars-Surface-And-The-Player-Holds-Still.md): there is no button, and a sideways swipe closes a player that is not playing.

**What was decided.**

1. **A close button on the mini player.** A small round × across the top edge of the card, with a hit area of 44 by 40 dp and the label "Close the player" for a screen reader. Pressing it closes the player. There is no question asked: nothing is lost and one press starts it again.
2. **Close is a real close, not a hide.** The new native `close` does what `stop` did (last sync, the Audiobookshelf session ended, a local session written and flushed, a clip still being captured finished) and then unloads the book. So the mini player, the lock screen controls and Android Auto's player end together. `stop` kept the book loaded and paused, so a book that was "closed" came back when the app was opened again in the same process.
3. **A closed player is not brought back by itself.** `ListenStore.closed` is set by `close` and cleared when a book is started on purpose (`play`, or the last book restored by a tapped Continue tile). While it is set, `canRestore` and `resumptionItems` say there is nothing to restore, so neither the next app start nor Android Auto's or a headset's resume brings the book back. The last book and its position are kept: the Continue tile and the library still offer it where it was left.
4. **The player's own "Close the player" item** (in its settings sheet) now calls `close` too. It had called `stop`, so it did not close anything on the native side.
5. **Downloads and syncs.** Closing does not touch downloads, which belong to the download manager and not to the player. A position sync that is in flight is the one `stop` already handles: the final position is sent with the session close, so a close never loses the place.
6. **One rule for the space above the player.** `FloatingPlayer` (moved into its own file, `lib/screens/listen/floating_player.dart`) gives the page a bottom padding of the player's height plus its gap, so the page ends where the player starts. Every list scrolls to its last row clear above the player and a floating button sits above it, whatever bottom padding the list sets for itself. It replaces the old way of telling the page the space as if it were a bar of the system's, which a list with its own bottom padding (the library's, for its floating button) ignored. Nothing changes when no book is loaded. The space opens and closes over 160 ms.
7. **The cause of the missing space.** `FloatingPlayer` measured the player only when it was itself rebuilt, and nothing rebuilt it when a book started, so the page often never learned that the player was there. It now measures again whenever the player's size changes.

**What it costs.** The page no longer shows through the bottom of the player's edge, because the page ends above it. The card grew a strip of 18 dp above it for the button, which the page leaves room for.

**What is not changed.** `progress_actions` still calls `stop` when it removes or resets the playing book's progress, which leaves the book loaded and paused. That is a smaller wrong thing than a close and is left for its own change.

**Not verified.** On a phone: how the button looks across the card's corner, that the lock screen and Android Auto controls end on close, and that Android Auto does not offer the closed book on connect. The tests use a fake native player.
