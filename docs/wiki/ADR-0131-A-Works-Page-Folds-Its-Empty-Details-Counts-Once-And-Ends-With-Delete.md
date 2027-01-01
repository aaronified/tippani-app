# ADR-0131: A work's page folds its empty details, counts once and ends with Delete

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #322.

**What was decided.**

1. **Three or more empty details are folded** behind one row, "Show empty fields", which names them. One or two are shown. A field
   that had a value while the page was open stays, so clearing it does not make it vanish, and a field Grimmory cannot hold stays
   with its dot. A row that is shown and empty still reads "not said". A dash on every row was not taken: it is the same column of
   nothing in fewer letters.
2. **Delete this work is the last thing on the page,** after the quotes, where Delete is on a quote's page. It stays a red button that
   asks first ([ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md)); the page has no menu
   to put it in.
3. **The number of quotes is said on "Read 37 quotes"** and no longer on the Quotes tile or in the list's heading, which reads
   "Quotes" with the number of chapters beside it. The number of favourites is said on their filter button alone.
4. **A favourite is a heart, on a quote as on a work** ([ADR-0037](ADR-0037-Works-Are-Rated-In-Half-Stars-And-Hearted-As-A-Whole.md)),
   which is what the web app draws. The star means a rating, and a saved word in the dictionary.
5. **A bare page number under a book's quote reads "p. 999".** Anything else typed there is shown as typed.

**What it costs.** Filling an empty field takes one press more. On a work with thousands of quotes Delete is a long way down; a work
can also be deleted by selecting it in the Library. A Kindle location typed as a bare number would read "p." too.
