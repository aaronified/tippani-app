# ADR-0114: An audiobook has one home, its work's page

- **Status:** Accepted. The owner approved the mockup, 16 December 2026. Changes where [ADR-0058](ADR-0058-Audiobookshelf-Is-Available-Through-The-Server-Or-A-Direct-Sign-In.md)'s Listen button leads.

## Decision

1. **Listen (Resume) on a work's page plays.** It starts or resumes the audiobook and shows the full-screen player; it no longer opens the Audiobookshelf page first. One function, `playItem`, starts a book, and the work page, the Audiobookshelf page and Continue all call it.
2. **The audiobook tile on the work page still opens the Audiobookshelf page**, which is now the book's detail page: narrator, length, chapters, bookmarks, download.
3. **Lists of audiobooks open the work.** A Continue tile, a Browse row or a History row opens the work's page when `editions.byRemote('abs', id)` finds a work, and the Audiobookshelf page when it does not (a book not mirrored into the library).
4. A work page is opened on a route named `work/<id>`, so a screen that sits over it can tell which page is under it.

## Why

The reader thinks of the book, not of the server's copy of it: the quotes, the shelf and the audiobook belong together on one page, and the Audiobookshelf page stays the place for what only the audiobook has.
