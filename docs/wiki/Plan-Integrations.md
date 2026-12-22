# Plan: connected services

Source of truth: this page. **Planned, not built.** (Checked 11 December 2026: no connected-service code is in `lib/`.) The owner, 29 November 2026: "we will add login and sync with letterboxd, storygraph, steam, etc."

## What it is for

Pull what the reader already keeps elsewhere into the library, and push back what they do here: the shelf status, the dates of each read, the star rating and the favourite. It sits beside the sources ([Plan: listen](Plan-Listen.md)): a source holds the thing itself (Audiobookshelf the audiobook, Grimmory the book file, Jellyfin the video); a connected service holds the reader's record of it.

| Service | Holds | Would read | Would write |
|---|---|---|---|
| Letterboxd | films, shows | watched films with date and stars, watchlist, likes | watched, rating, like |
| StoryGraph | books | read, reading, to-read, stars, dates | status, rating, dates |
| Steam | games | owned games, hours played, last played | nothing (read only) |
| Goodreads, Trakt, others | books, shows | later, once the first three show what the shape of a service is | |

## Before any of it is built

1. **Ratings exist first.** [ADR-0037](ADR-0037-Works-Are-Rated-In-Half-Stars-And-Hearted-As-A-Whole.md): the server and the app hold a work's rating and favourite. No service can be connected until there is somewhere to put them.
2. **Editable read history.** Each read has a start, an end and an outcome, and the reader can change, add and delete them. A service's dates need a place to land that the reader can correct.
3. **Check what each service allows.** To verify against the service's own documentation before writing code, not assumed here: whether Letterboxd gives a personal sign-in or only approved partner access; whether StoryGraph has an API at all or only a data export; what Steam's Web API needs (a key and a public profile). Where a service has no API, the fallback is the file the service lets the reader export, imported by hand, which the app already knows how to do for other files.
4. **The decisions that stand in the way.** ADR-0008 (Tippani looks outward only on a person's request) and ADR-0011 (no social features, no federation) were written for the server. A connected service talks to a third party on the reader's behalf, so it needs its own decision: what is sent, when, and that nothing is sent without the reader pressing it or turning a service on.

## Shape

- A **Services** tab beside Tippani and Audiobookshelf on the Server screen, one block per service: sign in, what it will read, what it will write, a Sync now button, and the last result in words.
- **Matching** works the way the Audiobookshelf mirror does: by title, creator and year, silently when sure and as a question when not. A match is kept as a link so a rename does not unmake it.
- **Direction** is chosen per service and per kind of data, with reading on by default and writing off by default.
- **Conflicts** are chosen per item and never by a rule ([ADR-0016](ADR-0016-Conflicts-Are-Chosen-Per-Item-Never-By-A-Rule.md)).
- **Secrets** live in the Keystore vault, as the Audiobookshelf sign-in does ([ADR-0036](ADR-0036-Listening-Is-Native-And-The-Audiobookshelf-Sign-In-Lives-In-The-Keystore-Vault.md)).

## Order

1. Ratings and favourite on works (server, then app).
2. Editable read history.
3. Steam, read only: the simplest, and it fills the games the library has none of.
4. Letterboxd.
5. StoryGraph, by API or by export, whichever it allows.
