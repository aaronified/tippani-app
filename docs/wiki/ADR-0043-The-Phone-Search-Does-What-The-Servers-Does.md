# ADR-0043: The phone search does what the server's does, so the phone never asks the server to search

- **Status:** Accepted. The owner, 30 November 2026: "The phone search should be on par with the server's, and thus no server search will be needed on the phone."

**Decided.** The Search page (the globe button in the Library search box) searches the phone's own library only. The call to the server's `/search` and `/search/vocabulary` is gone (`PairedSearch`, `ServerSearch`, `ServerSearchScope`, the "could not be reached, so this searched the phone" fallback and the banner that said the server forgives typos). What the server's search did is now done on the phone:

1. **Words are matched one by one.** The box is split into words. Every word must be found, as the start of a word or inside one (the phone keeps matching inside a word, so nothing that matched before stops matching), in some field of the same work or quote; the words need not be in the same field or in the same order. `shaw red` finds *The Shawshank Redemption*. A work is read through its title, creator, subtitle, series, cast, genres, publisher and ISBN; a quote through its words, translation, note, speaker, tags and its work's title and creator.
2. **A quoted run is one exact phrase**, in one field, in the order typed, ignoring case. A quote mark that is never closed is dropped and its words are read as loose words, as on the server.
3. **The Library box reads words the same way**, in SQL for quotes (one `LIKE` group per word, ANDed) and in Dart for works (`workMatches`), so the box and the page agree. `%` and `_` are still the characters typed. The `tag:`, `by:` and `in:` tokens of the box are taken out before the words are read and work as before.
4. **Typos are corrected when nothing is found.** `lib/search/typo_correct.dart` is a port of the server's `correct.go` and `levenshtein.go`: a word of under 3 letters is never corrected; a word that is, starts, or sits inside a word of the library is not a typo; otherwise it becomes the nearest library word within 1 edit (3 to 5 letters) or 2 edits (longer), a tie going to the lowest distance, then the word in most works and quotes, then alphabetical order. The last word is measured against the start of each library word, so a slip in a word still being typed is corrected too. A phrase is never corrected. The library's words are those of the works (title, creator, subtitle, series, cast, genres, publisher) and the quotes (words, translation, note, speaker, tags). The search is run again with the corrected words only if that finds something, and the page says "Showing results for [word]" with a second line "Search instead for [typed]" (`lib/widgets/did_you_mean.dart`, on the Library box and the Search page). Pressing the mended word puts it in the box; pressing the typed one searches exactly as typed until the text changes.
5. **The genre and series facets work.** They read the work's details (`WorkDetails.genres`, `series`), and the facet suggestions offer the genres and series on the phone.
6. **Best match first.** Within works, and within quotes, a word in the title (a quote's own words) comes before a word only in another field; for each word a whole word comes before the start of a word, which comes before the inside of a word; equal scores keep the order the store gave (title order for works, newest first for quotes).

**Why.** The phone already holds the whole library, and ADR-0003 makes the app work with no server. A search that is better when paired and worse when not was two searches to keep honest, and a request per keystroke. With the rules on the phone the result is the same paired or not, offline too.

**Rejected.** Keeping the server search for the paired case and the phone's as the fallback: it keeps both code paths and the wording about which one answered. SQLite FTS5 on the phone: Android's SQLite does not promise it (see `Developing.md`), and a personal library is small enough to read in Dart.

**Costs and differences from the server.**

- The phone reads the library in Dart for each search (works, and all quotes for the correction pass), which is fine for thousands of rows and not for a hundred thousand. The correction compares each correctable word with every distinct word of the library, and runs only after a search found nothing.
- Matching is `LIKE` for quotes, which folds case for plain letters only (SQLite's rule), so a capital outside A to Z in a quote's words may not match its lower-case form; works are matched in Dart and fold every letter.
- A word inside a word matches on the phone (the server needs the start of a word); the correction treats such a word as live, so it is not corrected.
- The server's ranking is FTS5's; the phone's is the simple rule above.
- Authors, characters and speakers found by name are the phone's own lists, built from the credit of each work and the speaker of each quote, not the server's people table.

See also [ADR-0042](ADR-0042-A-Search-Result-Shows-Why-It-Matched.md), which marks the matched words and now marks each word of a query, and [ADR-0003](ADR-0003-The-App-Works-On-Its-Own.md).
