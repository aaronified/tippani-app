# ADR-0116: A work's year can be circa, as it is on the server

- **Status:** Accepted and built. The owner, 17 December 2026, after setting a work's year to 300 BCE and asking whether a circa flag had been dropped: it never existed in the app for works.

## Decision

1. **A work keeps `yearCirca`** beside its year (library schema 14, column `year_circa`, no for every work already here). It is only ever true while the work has a year: removing the year clears it.
2. **The server's names are `published_circa` on a book and `release_circa` on a film, show or game.** They sync exactly as the year does: a pushed work sends the flag with the year, a pulled one takes it, and the flag is part of what the two sides compare. It is added to the fingerprint only when true, so no work that never had it changes the fingerprint it was last agreed under.
3. **The Year row's dialog and the work form carry a Circa switch**, the same chip and word as a quote's date. The year and the flag are one edit: one tick, one write.
4. **One helper draws it**, `workYearText`, next to `yearText`: "c. 300 BCE", "c. 1558" (token `app.detail.circa_short`). The work page header and the Year row, and a work's row on a shelf, use it.
5. **Eras use the year alone.** A circa year sits in the era its number says; [ADR-0110](ADR-0110-Eras-Follow-The-Library-Centuries-Joined-Up-To-Four-Eras-And-Split-To-Decades.md) is unchanged.

## Why

A year before the common era is nearly always an estimate, and dropping the estimate on the way to the server turns "about 300 BCE" into a claim of exactly 300 BCE. The phone had to say it, and to keep what the server says, or a sync would erase it.

## Not done

- **The Markdown export** (ADR-0014) still writes the plain year: the server's importer reads `year:` as a number and has no
  key for circa, so writing "c. 300" would lose the year on import. It needs the server's importer to learn one first.
- The bulk "Set one field" Year leaves each work's flag as it was.

The people console's list of works to put a character on reads the server's `published_circa` / `release_circa` and prints
the year through `workYearText` (review F-063). Search draws a work through the shelf's own row, which already did.
