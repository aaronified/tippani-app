# ADR-0042: A search result shows why it matched

- **Status:** Accepted. The owner, 30 November 2026, with a mockup of two options: "A & widen." They had asked: "Can we highlight the match when searching? It might be hidden within a long list of authors or some other parameters (then show only that param as extra)."

**Decided.** In the Library search on the phone:

1. The letters typed are marked wherever the result already shows them: a work's title and maker, a quote's words, its work's title and the line under it.
2. When the match sits in a place the card does not show, one extra line names only that field and a short piece of it around the match, for example `Series Trojan Cycle` or `Note …a troublesome misattribution…`. It is plain text under the card (option A of the mockup, not a chip). It never lists the other fields.
3. What counts as shown: a work's title and the first name of its credit. A match in a later name of the credit gets the line. A quote's words count as shown for their first 160 characters (a card shows five lines); a match further in gets a line with the piece around it. The work's title and maker in a quote's header count as shown.
4. The phone's search for works is widened from title and maker to the subtitle, the series, the cast (character and actor), the genres, the publisher and the ISBN. Quotes already matched on their words, translation, note, speaker, work title, maker and tags; that does not change. The works are filtered in Dart, because those fields sit in the work's details, not in columns.
5. While a search is on, works are not stacked, so each match is seen on its own tile.

**Not done.** The server's own search (the globe button) is not touched: it already forgives typos and reads credits and tags, and its result screen does not mark matches yet. Whether the two searches become one is the owner's open question; the marking is written as plain functions (`lib/library/search_match.dart`) so either can use it.

**Costs.** The widened works search reads every work's details in Dart for each search, which is fine for a library of thousands and would not be for a hundred thousand. A match inside a long quote past 160 characters is named in a line even when five lines of a narrow card might have shown it; the line is cheap and never wrong.
