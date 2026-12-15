# ADR-0108: Series order, merge, a number of its own, and years before 1000

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 15 December 2026: "Need a series # level sort", "Need a series merge option", "The bulk change should have series as well. And we need a separate series # field. Not the same series field doing double duty", "Unable to set bce or before 1000 ce dates".

**Sort.** The Sort menu has **Series order**: by series name, then number (a book with no number after the numbered ones), then title; books in no series come last. Grouped by Series with this sort, each series reads in order.

**Merge.** Each series heading (Library grouped by Series) has a merge button. It lists the other series; the one picked takes every book of this one, each keeping its number (a book with none takes the next free one). The server is told for every book it holds; a book it does not hold yet waits, as in [ADR-0107](ADR-0107-A-Series-Has-A-Plus-That-Searches-The-Library-Then-Online.md).

**Two fields, not one.** A work's page has **Series** (the name alone) and **Series #** (the number), each with its own pencil; changing one leaves the other. The phone still keeps the two joined as "Name #3" in its own copy, because the stacks and the sort read it; the joined form is never shown or typed. On a selection, **Set one field** offers **Series** (sets the name, keeps each number) and **Series #** (numbers the selected books from the number given, one after another in the list's order; a book in no series is skipped).

**Years.** The year on a work is typed as digits with **CE** and **BCE** beside them, in place of a date picker that stopped at 1000. A BCE year is kept as a negative number, which is how the server holds it (-4000 to 3000, no year 0), and is shown as "400 BCE".

**Rejected.** Typing a minus sign for BCE: nobody says "minus 400". Changing how the phone stores the series: the sort and the stacks read it, and nothing the reader sees depends on it.
