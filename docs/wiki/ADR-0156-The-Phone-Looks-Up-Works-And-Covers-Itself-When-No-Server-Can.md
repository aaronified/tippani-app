# ADR-0156: The phone looks up works and covers itself when no server can

- **Status:** Accepted and built (second stage of issue #434): books, films, shows, games and covers. People, characters and cast are the third
  stage. Tested against a fake HTTP client with the server's own supplier answers; **not verified on a phone, nor against a live supplier.**

The owner, 25 December 2026: *"the app and server both should be able to look things up individually"*. Asked which lookups and sources, 26
December: *"Everything possible."* Until now every lookup went through the server ([ADR-0026](ADR-0026-The-App-Fetches-And-Edits-Metadata-Where-The-Web-Does.md)).

## Decision

1. **A server that answers does the looking, as before.** The phone does it when no server is paired, or when the server cannot be reached or fails
   on the lookup (no connection, too slow, 429, an answer that cannot be read, or a 5xx). A refusal (400, 401, 403, 404) and "nothing found" are
   answers.
2. **The phone asks what the server asks** (`lib/lookup/`, from `internal/metadata`): the same suppliers, requests, merging, ranking and filters,
   so a work has the same fields whichever side looked. A screen says **Looked up by this phone.**
3. **Keys come from [ADR-0155](ADR-0155-The-Suppliers-Keys-Are-Kept-On-The-Phone-And-An-Admins-Are-Kept-In-Step-With-The-Servers.md)'s
   `SupplierKeyValues`.** A phone that is not an admin's has no built-in TMDB or TheTVDB key, so the screen says the source needs one and offers
   Keys and credentials. Google Books, Open Library, Wikidata, Wikipedia, Fandom and Letterboxd are asked without any.
4. **Nothing secret comes back out.** A TMDB key travels in the address and cookies and keys in headers, so a failed request is a kind and a status
   with no address, header or body; the lookup code logs nothing; cookies and authorisation headers do not follow a redirect to another host. A
   request carries what the lookup needs and the name `Tippani/1.0` (a browser's for the three pages that refuse anything else, as the server does).
5. **Limits:** 10 seconds a request, 4 MB an answer, 3 MB a page, 10 MB a picture. A supplier that fails does not stop the others.
6. **What is taken is saved in the phone's library** ([ADR-0003](ADR-0003-The-App-Works-On-Its-Own.md)). Linking keeps the suppliers' ids with
   the work. A checked change to a work the server has too is applied on the phone and sent with the writes that wait; to a work only the phone has,
   applied on the phone. A new work's description, genres, series, publisher, subtitle, pages and ISBN go up with it, and never a supplier's id,
   which would have the server fetch the record over what the reader kept.

## What is looked up where

| The server's lookup | On the phone |
|---|---|
| Books by ISBN, or title and author: Google Books and Open Library, merged and ranked | Yes |
| One Google Books volume, for a book linked to it | Yes |
| Films and shows: TheTVDB, then TMDB | Yes |
| Games: IGDB, and Wikidata where IGDB has nothing or no key | Yes |
| One record from TMDB, TheTVDB, IGDB or Wikidata (Find it online, then Link) | Yes, without its cast |
| Fetch metadata: field by field, with each supplier's offer | Yes |
| Letterboxd, Wikipedia and Fandom in a film's or game's check; a game found by its exact title | Yes |
| Fill every work's gaps, and fetch missing covers | Yes: only empty fields and covers, never a title |
| Cover pictures: the catalogues', Amazon by ISBN, Amazon's search with a cookie, Google's images when switched on | Yes |
| Cover from a link | Yes, any host, as the server takes a link a reader typed |
| A book by its ASIN, from Amazon's product page | No: the phone keeps no ASIN, and no screen sends one |
| A book's facts read out of its attached file | No: the files are the server's |
| Cast, people, portraits, character art and signatures | Yes: the third stage ([ADR-0157](ADR-0157-The-Phone-Looks-Up-People-And-Casts-Itself-When-No-Server-Can.md)) |
| Works saved twice, and merging them | No: it compares and changes the server's library, and is not a lookup |

The dictionary's word lookup, the Test button for a key and a reader's own Audiobookshelf and Grimmory are not lookups of a work, and are
unchanged. The server refuses a typed link to a private address; the phone does not, because its own network is the reader's.

## Why not

- **The phone first, the server second.** The server has the keys, the files and the other readers' records, and two sides asking would disagree.
- **A client library for each supplier.** Each is one or two requests; `package:http` is already here.
- **Sending a supplier's id with a new work.** The server would fetch the record again and write it over the reader's own words.

## Consequences

- Changing the cover of a work the server has still needs the server. A cover chosen for a work it has not got stays on the phone when that work is
  later synced.
- A book linked while the paired server cannot be reached keeps the link on the phone only.
- The quick "add a work" opened from the quote form has no Look up details, with or without a server.
- A supplier that changes its answer now needs a fix in two places.
