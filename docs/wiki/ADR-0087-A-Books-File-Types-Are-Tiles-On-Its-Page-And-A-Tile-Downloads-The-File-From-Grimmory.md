# ADR-0087: A book's file types are tiles on its page, and a tile downloads the file from Grimmory

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 11 December 2026: "There is no way to download the epub / mobi / pdf books. And unlike the audiobooks, they do not show their pills."

**The cause of the missing pills.** The book's page drew a tile for the audiobook (from its Audiobookshelf edition) and a generic "book file" tile, and never read the file types the server names (`formats`, ADR-0075), which only the list's pills used.

**What was decided.**

1. A book's page draws one tile for each non-audio file type in `formats` (EPUB, PDF, MOBI, AZW3, CBX, FB2), by its name. The corner says where it is: a cloud (on the server), a tick (on this phone).
2. Pressing a cloud tile asks the server where the file is (`GET /books/{id}/grimmory-file?format=`, [Tippani ADR-0968](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0968-A-Books-File-Is-Fetched-From-Grimmory-By-The-Phone-With-A-Token-The-Server-Hands-Over-And-Never-Carries.md)) and downloads it straight from Grimmory with the short-lived token, as the audiobook's bytes come from Audiobookshelf. The file is kept under the app's own folder, one per book and type; "on this phone" is the file being there. A refused or broken download leaves no half file, and the tile says so and can be pressed again.
3. Pressing a tick tile opens the file with the phone's share sheet, which lists the readers it has (Tippani's ADR-0010: no reader of our own, which this does not yet change).
4. Without the server's `grimmory-files` feature the tile is a pill and does nothing.

**Not done:** a list of downloaded books in the Downloads tab, a way to remove a file from the phone, and a Wi-Fi-only setting. Each is a separate change.

**Amended 11 December 2026.** The owner: "when i click them, they show a download button for a second and then nothing. No error toast, no download confirmation, no page where i can check". A failed download had been kept as a state and shown nowhere but a tooltip. Now the work page says in a message when a file is saved and, when it is not, why, with Try again; a failed tile wears a warning badge; and the Downloads screen lists the files on the phone (title, type, size) with open and delete.
