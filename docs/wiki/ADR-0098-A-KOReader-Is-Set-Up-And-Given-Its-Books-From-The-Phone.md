# ADR-0098: A KOReader is set up, and given its books, from the phone

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built; waits on the server's KOReader routes (aaronified/tippani pull request 140, not yet released, features `koreader-setup` and `koreader-shelf`). A server without them shows nothing new.

**What was decided.**

1. **Settings > Servers and sync > KOReader is the setup screen.** It shows the server address to type into the plugin, a **Make a pairing code** button, the code with when it stops working, the menu path in KOReader (Tools > Tippani > Pair with Tippani) as words, four steps ticked as the server hears them (paired, connected, reading progress sent, notes sent), and the devices with when each was last seen and how many books are on its shelf. The row sits with the other servers the Tippani server talks to (ADR-0079) and, like them, is there only on a paired phone; on a server without `koreader-setup` it says to update the server.
2. **Nothing runs on a clock.** The app wakes on no timer (ADR-0019), so the steps do not poll. The screen reads once when it opens, and again when the reader presses **Check again** or pulls the page down. A code is made only by the button.
3. **A book's page has a KOReader button** beside Share, for books. It lists the reader's KOReader devices in the app's own popup, each row saying what pressing it does ("Add to Kobo" or "Take off Kobo", from the shelf the server holds), and the choice is made at once and said in a toast. Two devices with one name are told apart by their number.
4. **A book with no ebook in a library folder is not an error.** The server answers 409; the app says so in a sentence and changes nothing.
5. **Server-only, so greyed when it cannot work.** A phone with no server, or a book the server does not hold yet, sees the button greyed, and pressing it says "The server keeps this. Pair the phone to change it." (as the page's greyed fields do). A paired phone whose server lacks `koreader-shelf` sees no button at all.
6. **One service, one route set.** `KoreaderService` (`lib/tools/koreader_service.dart`) is the single door both screens use, wired through `Harness` and `KoreaderScope` as the metadata service is; the wire is `lib/api/koreader_gateway.dart`.

**Rejected.** A timer polling the setup until the plugin answers: it breaks the no-timers rule for a screen that is open for a minute. A second picker for devices: `pickOne` is the app's own list and already carries the themed look. Caching the shelves on the phone: a stale shelf would show a book on a device that has lost it.

**Not verified.** Tested against a stand-in server only (`test/koreader/`); no real KOReader, no released server and no real phone has been used.
