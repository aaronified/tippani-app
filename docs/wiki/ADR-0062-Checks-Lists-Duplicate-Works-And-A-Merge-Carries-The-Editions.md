# ADR-0062: Checks lists duplicate works, and a merge carries the editions

- **Status:** Accepted. The owner, 4 December 2026: "in the library or movies boards, i must be able to merge multiple titles. The checks screen should also show me the list of possible duplicates across servers (tippani annotation only books, abs books, grimmory books, etc)." The owner left the three scoping questions unanswered; the choices below are the assistant's and are open to change.

**Decided.**

1. **Merging in a selection already existed** (select works on the Library or Movies board, then the join button, `BulkOps.mergeWorks`). It moved the quotes and deleted the others, and **dropped any edition** the deleted work held, so merging a mirrored Audiobookshelf work into a bare one lost the audiobook. A merge now moves each edition to the survivor (marked `user`) and gives the survivor a cover it lacks.
2. **Checks has a Duplicates tab** (`lib/screens/duplicates_tab.dart`), on the phone, with no server call. `findDuplicates` groups works of one family (books together, films, shows and games together) by title and first author, using the mirror's own matching (`match.dart`). A work with no author joins the one author its title has, and is not guessed among several. Sources need no code of their own: a work from Audiobookshelf, an import or the keyboard is a work, and a future Grimmory book will be one.
3. **The survivor is suggested, never imposed:** most quotes, then most editions, then the oldest. Each group is radio rows; pressing Merge asks first (danger style, ADR-0060) and merges into the chosen row.

4. **A spelling variant is found.** Two titles one slip apart (one edit under 12 letters, two beyond; none under 5) are the same title when the first author agrees. Titles that differ in a number are volumes and never match.
5. **"Not duplicates" is remembered** on the phone (`DismissedDuplicates`, keyed by the works in the group). A group that gains a work is asked about again.

**Not a gap.** A work held only on the server is compared once the phone has it: every sync pulls all books and movies (`PullSync`), so the phone's library is the server's. The server's own duplicate finder (`/metadata/duplicates`) stays on the metadata tools.

**Not done.** The FTS5 index is not used here; edit distance over normalised titles needs no index.
