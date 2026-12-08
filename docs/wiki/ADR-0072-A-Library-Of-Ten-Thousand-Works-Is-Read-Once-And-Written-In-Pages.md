# ADR-0072: A library of ten thousand works is read once and written in pages

- **Status:** Accepted. The owner's request, 8 December 2026: the app has to stay usable with 10,000+ books and 50,000+ quotes, a
  Grimmory or Audiobookshelf library mirrored into it; fix everything the scale audit found and leave nothing. It refines ADR-0015
  to ADR-0019 (how sync reads and writes) and ADR-0028 (how a material is drawn); none of their rules change. The two owner decisions
  at its end were made in [ADR-0073](ADR-0073-A-Sync-Reads-What-Changed-Since-The-Last-One.md), once the server had built them.

**Decided.**

- **No list is cut short, and a long one is paged.** `quotes()` and `works()` return every row unless a page is asked for (`limit`,
  `offset`); a screen that shows a long list loads a page at a time as it scrolls and gives the whole count with `countQuotes()`, so
  Select all, a group and a count always mean all of them. The silent caps of 200, 500 and 1,000 are gone.
- **`changes` is the reader's, `updates` is everyone's, and `bulk` is how many rows are written.** `changes` fires for the reader's own
  edits and is what the automatic sync counts; `updates` fires for any write, and is what a screen follows. A sync, the Audiobookshelf
  mirror and a metadata fill write inside `bulk(() async {...})`: one transaction, no `changes`, one `updates` when it commits. The reader's
  own changes made many at once use `bulk(..., edit: true)`: one `changes`. A bulk holds a page of rows (`pagedWrites`, 500), never a
  network call: what has to go to the server is made after the page is written, and the event loop runs between pages.
- **The database writes through a log.** WAL with `synchronous = NORMAL`, folded into the file after every bulk, a restore and on close,
  so the file alone is still the whole library for Android's backup.
- **The works are read once and shared.** `worksIndex()` gives every work with its lookups (by id, by credited name); it is kept until a
  work is written, so the tabs, the search and a sync read the shelf once. A sync reads the library once (the index, then every quote)
  and keeps what it writes in step in memory.
- **Tabs and boards are built when first opened.** Nothing reads the library for a page nobody has looked at.
- **Typo correction reads an index of words.** The library's words are kept in an FTS vocabulary, so "Did you mean" reads the few that
  could stand for what was typed, not every quote.
- **A cover is decoded at the size of its tile**, and the cover cache remembers which files it holds (so a kept cover draws in the
  first frame), fetches at most four at a time, the most recently asked first, and drops a fetch nobody waits for any more.
- **Twins are found by lookup.** A work or quote the phone never sent is matched to the server's copy through an index built once (by
  realm and squashed title, or by work and squashed words), which finds exactly the match the old comparison of every pair found:
  a thousand works against ten thousand is a thousand lookups (under a second) instead of ten million comparisons (about a minute with no
  frame drawn).
- **A long answer is read away from the screens.** An answer of 256 KB or more is decoded on a worker isolate; a short one where it is.
  A sync reads `/books` and `/movies` once: the push hands the pull the lists it read, with what it made.
- **A long page builds what is on the screen.** A work's sheet lays out its sections at once and its quotes as they scroll into view, and
  orders them again only when the quotes or the order change.

**Owner decisions, not made here.**

- **Incremental sync** (`?updated_since=`): every sync still reads every list. It needs the server to say what was deleted since a time
  (tombstones, or a deletion log with its own retention) as well as what changed, because a list of changes alone cannot tell the phone
  what to remove; and a Go change to every list handler. Until then the wipe guard (ADR-0017) stays the only defence against a list that
  comes back short.
- **Server thumbnails**: the server sends a cover at its original size (often 1,500 to 3,000 pixels) and the phone shrinks it. A
  `?w=` thumbnail route needs a Go change and a cache on the server's disk with a rule for when it is cleared.

**Why.** Each of these was measured on a synthetic library of 10,000 works and 50,000 quotes: three copies of the works and a copy of every
quote in memory, every write telling every screen to read everything again, a first sync writing sixty thousand rows one transaction at a
time, and a push comparing every pair of works for fifty-five seconds on the thread that draws.

**Instead of.** A cap on what is shown (it hid quotes and made counts lie); a notification debounce alone (the writes themselves stayed one
transaction each); a background isolate for the whole sync (the store already runs SQLite off the screens, and the cost was in the shape of
the work, not where it ran).
