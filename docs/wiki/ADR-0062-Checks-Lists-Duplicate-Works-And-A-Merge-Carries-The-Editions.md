# ADR-0062: Checks lists duplicate works, and a merge carries the editions

- **Status:** Accepted. The owner, 4 December 2026: "in the library or movies boards, i must be able to merge multiple titles. The checks screen should also show me the list of possible duplicates across servers (tippani annotation only books, abs books, grimmory books, etc)." The owner left the three scoping questions unanswered; the choices below are the assistant's and are open to change.

**Decided.**

1. **Merging in a selection already existed** (select works on the Library or Movies board, then the join button, `BulkOps.mergeWorks`). It moved the quotes and deleted the others, and **dropped any edition** the deleted work held, so merging a mirrored Audiobookshelf work into a bare one lost the audiobook. A merge now moves each edition to the survivor (marked `user`) and gives the survivor a cover it lacks.
2. **Checks has a Duplicates tab** (`lib/screens/duplicates_tab.dart`), on the phone, with no server call. `findDuplicates` groups works of one family (books together, films, shows and games together) by title and first author, using the mirror's own matching (`match.dart`). A work with no author joins the one author its title has, and is not guessed among several. Sources need no code of their own: a work from Audiobookshelf, an import or the keyboard is a work, and a future Grimmory book will be one.
3. **The survivor is suggested, never imposed:** most quotes, then most editions, then the oldest. Each group is radio rows; pressing Merge asks first (danger style, ADR-0060) and merges into the chosen row.

**Not done.** "Not a duplicate" is not remembered, so a false pair stays listed. Matching is exact on normalised title, so a spelling variant is not found; the FTS5 index (ADR-0061) could widen it. A work held on the server but not on the phone is not compared.
