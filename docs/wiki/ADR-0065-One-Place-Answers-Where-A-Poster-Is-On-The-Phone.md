# ADR-0065: One place answers where a poster is on the phone

- **Status:** Accepted. The owner, 6 December 2026: "Everything should have one source."

**Decided.** `Posters.of` (Kotlin) is the only answer to "is this book's poster already on the phone". It looks in the book's download first, then in the cache of the book being continued (`ContinueCache`, one book, replaced when another is played). The widget, Android Auto's Downloads tab, the player state sent to Dart (so the mini player and the full player) and the `posters` call (so the Continue row and Downloads) all ask it. A screen does not look for a poster file itself.

The book being continued has its poster and details (narrator, series, description, year) saved when it is played or resumed. A downloaded book keeps the same fields in its download record; a book downloaded by an earlier build gets them when Downloads opens with the server reachable (`backfillDownloads`).

A poster on the phone is a `file:` address, which `Image.network` cannot open. `coverImage` in `abs_cover.dart` reads one from disk and fetches anything else; every cover widget goes through it.

**Why.** Each of the widget, Android Auto, the player and the Continue row had its own lookup, and each was right about a different set of books. Downloaded books showed a plain book icon in Downloads even with a poster on disk, because the loader could not read the file.

**Costs.**

- Only the latest continued book is cached. A book left a week ago shows its poster from the server, and nothing offline.
- The cached poster is fetched through the Tippani gateway on play, so a play with no network saves nothing.
- The mini player's tint (three hues picked from the poster, dark accents in the dark theme and light in the light one) is read from the same poster, so it follows whichever copy `Posters.of` found.
