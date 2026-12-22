# ADR-0096: The reader keeps bookmarks on the server and every phone

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. From the owner's reader comparison (Readest and Kobalt both have bookmarks; Kobalt names them). The server half is Tippani ADR-0970 (`/bookmarks`, feature `bookmarks`). **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**

**What was decided.**

1. **A bookmark is its own mark**, not a highlight: a place (the edition's CFI), a fraction, the chapter it was in, and a name the reader may give it. The key on the server is work plus location.
2. **The bookmark button in the reader's top bar** marks or unmarks the page in view; its glyph is filled in the accent colour when the page is marked. A page reflows with the font, so a bookmark within half a page of the page in view counts as on it.
3. **The Contents sheet has two lists**, Chapters and Bookmarks. A bookmark opens the book at it, is renamed (the name replaces the chapter in the list) and is deleted from its row.
4. **Kept on the phone and mirrored**: a bookmark is written to the phone first and pushed; opening the list asks the server, brings in bookmarks made elsewhere, sends those only this phone has, and drops those the server no longer lists.

**Rejected.** Bookmarks as a kind of note: they would sit among quotes and be searched, exported and counted with them. Named pins with custom icons (Kobalt): a name is enough until the reader asks for more.

**Not verified.** No real phone; the top-bar button and the Contents tabs are untested by a widget test because the reader screen needs a WebView, so the store and its server mirror are what the tests act on. The excerpt field the server offers is not sent.
