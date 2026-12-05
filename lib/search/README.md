# lib/search

The phone's search, which is the only search (ADR-0043). It reads the phone's own library and does what the server's search does.

- `search_terms.dart`: how a search box is read. `searchTerms` splits it into loose words and quoted phrases; `allTermsIn` says whether every term is in some field; `matchKind` and `matchScore` rank a match (a whole word, then the start of a word, then the inside of one). Pure Dart; the store, the screens and the tests share it.
- `typo_correct.dart`: typo correction, ported from the server's `correct.go` and `levenshtein.go`. `SearchVocabularyIndex` holds the library's words with how many works and quotes each is in, and `correct` returns the words with each slip replaced by the nearest library word. Used when a search finds nothing.
- `search_service.dart`: `LocalSearch`, which runs a search (words, scope, facets), ranks it, retries once with corrected words when it finds nothing, and lists what each facet can be.
- `search_models.dart`: the shapes a search answers with (`SearchResults`, `WorkHit`, `QuoteHit`, the groups), the facets, the scopes, and `parseQuery`, which takes `field:value` parts out of the words.

The Library box (the one search box; it also offers the people and tags the words name, through `LocalSearch.lookups`) matches through `lib/library/library_store.dart` (quotes, in SQL) and `lib/library/search_match.dart` (works, in Dart, and the marking of matches).
