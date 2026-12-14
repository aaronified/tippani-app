# ADR-0105: A book's status and its shelf are two things

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 14 December 2026: "Reading, completed, etc are statuses, and should be separate."

**What was decided.** On a book's page the control that said **Shelf** and offered Reading, Paused, Abandoned and Finished is now **Status**, because that is what those are: where the reader is with the book. **Shelf** is the control that was **KOReader**: it lists one chip for each paired KOReader or Readest, named for the device (the server's ADR-0976 makes every name unique), lit while the book is on that device's shelf. Pressing a chip puts the book on or takes it off at once and says so. The old popup of "Add to X / Take off X" rows is gone; a chip shows the state it would otherwise have to spell out.

**Rejected.** Keeping one control with two jobs. Calling the device control KOReader: Readest has shelves too, and a shelf is not the program.

**Not done.** The web still calls the status Shelf; its wording follows. No Library filter by shelf yet. A Readest shelf is fetched by hand over OPDS, because Readest has no plugin to sync it.
