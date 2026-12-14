# ADR-0103: A book can open in Readest, and its exported highlights are read from the folder

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built.

**What was decided.** Readest scrolls a long chapter more smoothly than KOReader on Android, so KOReader stays and Readest is offered beside it. Settings > Servers and sync > KOReader and Readest (named only KOReader in 0.24.0, under which the Readest choice could not be found) has an **Open books in** choice, KOReader or Readest, kept on the phone. Every "Open in" button (Downloads row, a book's page) then hands the file to the chosen app with the same VIEW intent and read grant as ADR-0099, addressed to `com.bilingify.readest`, and says plainly when that app is not installed.

Readest has no plugin and keeps its library and highlights in its own private storage, which no other app can read on Android 11 and later. So highlights come back by the one door Readest does open: its annotation export (`readest-annotations`, a JSON file). Put that file in the folder already chosen for KOReader's sidecars; **Import from KOReader** reads it like a sidecar, matches the book by Readest's file hash (the same partial MD5 KOReader uses) or by title and author, drops bookmarks (no text), and queues the highlights for approval in Pending imports. Highlights already imported are not sent again.

**Rejected.** Reading Readest's own folder: scoped storage forbids it. Forking Readest to add a Tippani sync: a second app's whole codebase to keep current. Moving a reading place from Readest: its export carries a page count, not a position the server can use.

**Not done.** Its highlights are not automatic (the export is a press in Readest). The reading place is synced through the server's kosync, in [ADR-0104](ADR-0104-Readest-Keeps-Its-Place-In-Step-Through-The-Servers-Kosync.md). Not run on a device or against a real Readest: the export format is read from Readest's source.
