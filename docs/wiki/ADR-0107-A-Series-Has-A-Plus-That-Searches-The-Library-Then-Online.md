# ADR-0107: A series has a + that searches the library, then online

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 15 December 2026: "Waiting locally."

**What was decided.** With the Library grouped by Series, each series heading has a **+**. It opens one search box. The library is searched first (title or author): pressing a book puts it in the series at once, numbered after the highest number the series holds. When nothing in the library matches, the same box offers **Search online for "…"**, which opens the add-a-book form on that title with the series already set; saving adds the book to the library and the series together, and the form's own **Look up details** finds the online record.

**A series waits locally for a book the server does not hold yet.** The server keeps a work's series and sync does not carry one, so a book new to the phone has no row for a series to be set on. The series is written to the phone's copy at once and kept in a small list (`series.pending`). The sync that gives the book a server id then sends it, from the hooks that run after a sync (`flushPendingSeries`), and the entry is dropped. A book deleted meanwhile is forgotten. This also applies to **Add to a series…** on a selection (ADR-0106), which no longer needs the server to be reachable.

**Rejected.** Creating the book on the server first and then setting its series: it makes adding online depend on the server being up. A new Series screen: the heading is where a series already is.

**Not done.** Online results are not listed in the box itself; the form's Look up details is where they are chosen.
