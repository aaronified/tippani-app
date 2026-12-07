# ADR-0071: Settings and Server are one screen, and Downloads has a tab

- **Status:** Accepted. The owner's request, 7 December 2026: merge the Server tab and Settings with better grouping so it is not one long list; the Audiobookshelf tab needs no place of its own; add a Downloads tab listing everything downloaded, from every source, as a grouped list. It supersedes ADR-0021's Server tab and the Server tab rows of ADR-0023 and ADR-0027.

**Decided.**

- The bottom bar is Home, Boards, Downloads (when the phone has the listening kit) and Settings. There is no Server tab.
- Settings opens on the connection to the server (address, status, Check again, Pair this phone), then one list of groups, each a page of its own: Library, Sync and devices, Preferences, Audiobooks and voice, Look, Administration, About and updates. A group appears only when the phone has something to put in it: Sync and devices needs an address, Administration needs an administrator.
- Audiobookshelf's sign-in and settings are under Audiobooks and voice.
- The broken-link mark of ADR-0033 sits on the Settings tab's glyph, now that the tab stands for the server.
- The Downloads tab is a list grouped by source: the Audiobookshelf books with the total on this phone, then the speech model for reading aloud when it is on the phone or coming. A book is opened, stopped or deleted with the same tile the old Downloads page used (`DownloadTile`), so the two cannot drift. A group with nothing in it is not drawn.
- The tour's server and sync stops point at the Settings tab.

**Why.** Two tabs held one idea: how this phone relates to its server and what it keeps. Nearly forty rows across them were reached by scrolling. Seven named groups put the connection, the most used and the first to break, in front, and the rest one press away.

**Instead of.** A Settings search box (more machinery than seven groups need); keeping Audiobookshelf as its own tab (it is a source of downloads and a setting, and the Downloads tab shows the former).
