# ADR-0085: A book's series comes with the sync, so a collection stacks without opening each book

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 10 December 2026: "i think the series identification is weak. I have the whole arsene lupin collection, but here I see only two marked as such. When i opened another one's details page, that got added there as well. I think the issue is the sync." The server half is [Tippani ADR-0967](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0967-A-Books-Series-And-The-Other-Details-A-Grimmory-List-Row-Carries-Are-Put-On-The-Book-On-Every-Sync.md).

**The cause on the phone.** A work's series was one of the details "fetched when the work's page is opened" (`WorkDetails`, `DetailsScope`). The change feed's book row already carries `series`, `series_index` and `isbn`, and the sync took the shelf state, the genres, the ratings and the file types from that row, but not these, so a book showed its series only after its page was opened. That is why opening one Lupin book "added" it. The server, for its part, was filling the series of a large library over many runs; that is the other half of the report.

**What was decided.**

1. The sync takes `series` and `series_index` from every book row it reads, in `_keepShelf`, with no page opened. The phone keeps a series as a name and its place (`Arsène Lupin #4`), which is what the stacks sort by, so the two server fields are joined (`joinSeries`): a name that already ends in a place, a place of 0, or none, is left as it is.
2. A row with **no** series does not blank the one the phone holds; a series that changes on the server comes down. The ISBN fills a blank and never replaces one.
3. A work that has only a series or an ISBN from the sync still counts as lacking its page details (`hasNoRecord`), so opening it still fetches the description, publisher and cast. The record is not "empty" for storage (`isEmpty`), so the series is kept.
4. Schema step 13 forgets the change feed's place. The feed sends only what changed after it, so a phone that already held the whole library would never be sent the series of books the server set long ago. The first sync after the update reads the whole library once, as after a restore, and every work takes its series.
5. The library already stacks works that share a series name (`stackWorks`, `series: true`), in the order of their places; a collection now forms without the pages being opened.

**What it does not do.** A book whose series Grimmory does not know stays without one. A suggestion in Checks, from the author and a shared name in the titles, is a separate change.

**What it costs.** The first sync after the update reads the whole feed once (a few pages for a library of hundreds of books).
