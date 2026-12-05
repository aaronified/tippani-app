# ADR-0064: One search box finds everything, and the separate search page is gone

- **Status:** Accepted. The owner, 5 December 2026: "Of course I want a single search bar that searches everything! Why is this even a question?"

**Decided.** The Library's search box is the only search. It lists the works and quotes the words match (ADR-0043, ADR-0061) and, under the box, offers the people (authors and directors named on a work) and the tags whose names the words match, as buttons. A person opens their page, or filters the library where the server's people are not known; a tag filters the quotes by it. Both go through the functions the chips on a card use (`pressChip`).

The search page, the globe button in the box, the search icon in the top bar and `openSearch` are removed. The search box on Home sends its words to the Library board and the Library searches for them.

**Why.** The page was a second box over the same library, reached by a button that looked like a search on a server. Two boxes meant two places to learn and two sets of rules to keep alike.

**Costs.**

- The genre and series filters of the page, and its sections laid out by kind, are gone. The box still matches a genre or series in a work's details, and `tag:`, `by:` and `in:` still narrow it.
- `LocalSearch.search` and the page's models (`SearchResults`, facets, scopes) have no screen using them; they are kept for the tests that pin the matching rules, and can go when those are folded into the Library's.
- A search runs inside one board (Library, Catalogue or Quotes). A word that only a quote holds is found in the Quotes board, not the Library board's works list.

See also [ADR-0043](ADR-0043-The-Phone-Search-Does-What-The-Servers-Does.md), which named the page.
