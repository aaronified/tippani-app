# ADR-0097: The lookup sheet has Wikipedia and Fandom beside the dictionary

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built; waits on the server's `GET /lookup/wiki` (Tippani ADR-0971, feature `wiki-lookup`). The owner, 11 December 2026: *"Alongside wikipedia, do fandom lookups. Tippani should enhance the metadata of already existing ones as well."* The second sentence is the server's half, filling gaps in existing works' metadata; see ADR-0971. **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**

**What was decided.**

1. **The Define sheet (ADR-0094) has three tabs: Dictionary, Wikipedia and Fandom.** The tabs show only when the server offers the lookup. A name or phrase that a dictionary cannot define (a character, a place, a ship) is what the other two are for.
2. **The server answers both.** The app asks `GET /lookup/wiki?q=&lang=&work_id=` and gets a Wikipedia summary in the book's language and a summary from the book's own Fandom wiki, either of which may be absent. One implementation serves the app and the web, the server's offline switch holds, and the wiki is found by the same guess the server already makes for a work's pictures and descriptions, which a phone cannot make.
3. **Asked on the tab, once per word.** Nothing is requested until the reader opens a tab, and the answer is kept while the sheet shows that word. Following a word in a definition returns to the Dictionary tab.
4. **Credit and link.** Each page carries its title, its summary and a link to the page, with the licence (CC BY-SA) named.
5. **No page says so.** A word with no page, a book with no wiki, an old server and no connection all read the same on the tab: no page for this. The reader is not told which, because none of them is something the reader can fix from the sheet.

**Rejected.** The phone asking Wikipedia and Fandom itself: it cannot resolve a work's wiki, and it would bypass the server's offline switch.

**Not verified.** Tested against a stand-in server only; the server half has its own tests, and no real phone has opened the tabs.
