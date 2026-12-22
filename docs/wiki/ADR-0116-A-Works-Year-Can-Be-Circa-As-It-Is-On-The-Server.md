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

## Built later

- **The Markdown export writes `year_circa: true` on the line after `year:`** when the year is a guess, for a book and for a
  film, show or game, exactly as the server's export does since the server's ADR-0980 gave its importer the key; an exact year
  writes no line, so those files are what they were. The app's own Markdown import reads it back (`year_circa:`, and the
  server's other spellings `year circa:` and `circa:`, as true, yes or 1), and only for a work that has a year. A work the file
  joins keeps its own year and flag, as the server's pair rule does.
- **The bulk "Set one field" Year makes the year exact.** Its sheet has one text box and no Circa switch, and point 3 makes the
  year and its flag one edit: a year typed there is the whole statement of it, so it cannot leave a guess standing that the
  reader did not see. A work that had the same number as a guess changes too, and is counted. Offering Circa on the sheet was
  left out: a bulk year is a correction of many, and a guess is said of one work at a time on its own Year row.

## Not done

- A bulk year cannot be set as a guess; a work's own Year row is where it is said.

The people console's list of works to put a character on reads the server's `published_circa` / `release_circa` and prints
the year through `workYearText` (review F-063). Search draws a work through the shelf's own row, which already did.
