# ADR-0061: The phone's search reads an FTS5 index, in a SQLite bundled with the app

- **Status:** Accepted. The owner, 4 December 2026: "Enable fts5 search … Fts5 is anyway bundled into sqlite (and can be used to run the checks)."

**Decided.**

1. The app opens its databases through `sqflite_common_ffi`, which runs the same `Database` API on the SQLite that `sqlite3` compiles into the app (FTS5 included). Android's own SQLite is reported to have FTS3/FTS4 and no FTS5, which is what `sqflite` alone would use. The folder is still the one `sqflite` used (`getDatabasesPath()`), so a library made before the change opens where it is. The stores are unchanged.
2. Schema version 9 adds two FTS5 tables with the `trigram` tokenizer, `quotes_fts` (text, translation, note, speaker) and `works_fts` (title, creator), kept in step with the rows by triggers and filled by a `rebuild` on upgrade. Trigram finds a piece of a word, which is how the Library box has always matched, so results do not change; they come from an index.
3. A word of three letters or more is looked up in the index; a shorter one, and tags, still use `LIKE`. If a SQLite without FTS5 ever opens the library, creating the index fails cleanly, nothing is left half made, and the search reads the rows as before.
4. Typo correction (`lib/search/typo_correct.dart`) is unchanged; it already ran when a search found nothing.

5. **Quotes are ranked by `bm25`** (5 December 2026) when the Library box has words of three letters or more: best match first over the quote's own words, quotes found only through their work or tag after those, date order within a tie. With no words, date order as before. The works list stays alphabetical: it is filtered in Dart (`workMatches`), not in the index.

**Not done.** The Checks duplicate finder over the same index; it uses edit distance on titles instead (ADR-0062).

**Costs.** The app carries its own SQLite for each CPU type, and the library file is larger by the index. Nothing was tried on a real phone: the first launch after the update builds the index and must be watched.
