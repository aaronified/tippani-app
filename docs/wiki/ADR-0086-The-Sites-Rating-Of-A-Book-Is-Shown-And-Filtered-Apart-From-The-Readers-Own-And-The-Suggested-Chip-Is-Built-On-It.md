# ADR-0086: The sites' rating of a book is shown and filtered apart from the reader's own, and the Suggested chip is built on it

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 11 December 2026: "We need the community ratings from grimmory for the books (that will be the basis of the quick filter chip well rated but unread). Quick filter needs the suggestion pill, not the ancient pill."

**What was decided.**

1. The server already sends `provider_ratings` on every book row ([Tippani ADR-0963](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0963-Public-Ratings-Are-Provider-Ratings-Kept-Beside-A-Book-And-Never-Stand-In-For-The-Readers-Own.md)). The phone keeps them with the book's details (`WorkDetails.providerRatings`) and they are never the reader's rating, never inherited as it, never shown in its place (ADR-0075).
2. **The sites' rating is one number** for the filter: the mean of each site's stars out of five, weighted by how many ratings it stands on (a site that does not say counts once), in half stars. 4.4 of 5 on Goodreads and 8.6 of 10 on Douban are both 4.3 and 4.4 stars.
3. The Rating filter gains a fourth choice beside Any, Book and Audio: **Sites**. The floors (3.0 and up and so on) and No rating then read the sites' number.
4. The book's page says what each site said, one line under the stars: "Sites: Goodreads 4.4 · Hardcover 4.2".
5. **The quick filter's "Well rated, unread" chip is Sites 4.0 and up, not started.** Before this it was 4.0 and up on the reader's own or inherited rating, which a book nobody has rated never has. The "Ancient and medieval" chip is gone from the Library's row: the Era filter still does it, and the row is for what a reader asks for most (ADR-0074's "what is used most goes in front").

**Not decided, left to the owner:** that "the suggestion pill" meant this chip. If a different one was meant, it is a change to one enum value (`WorkLens`).
