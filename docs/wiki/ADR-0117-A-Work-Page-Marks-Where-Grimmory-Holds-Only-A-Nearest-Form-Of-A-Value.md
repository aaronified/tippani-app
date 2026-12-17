# ADR-0117: A work page marks where Grimmory holds only a nearest form of a value

- **Status:** Accepted and built. The owner, 17 December 2026: Grimmory cannot hold every value Tippani can (a BCE year, a long description), so the server sends the nearest form and keeps the true one; the flag "need not have any UI other than an infodot". Server side: aaronified/tippani ADR-0978.

## Decision

1. **A work's details keep `grimmoryLimited`**, the list of `{field, why}` the server returns as `grimmory_limited` on a book (the list rows, `GET /books/{id}` and the change feed). Null means the server did not say (an older server: what is held stays); an empty list means none. It lives inside the details record the phone already keeps for server-owned, read-only data, so there is no schema change.
2. **It is read only.** It is never sent back, it is in no fingerprint, and reading it is never an edit or a conflict. A backup need not carry it: the next sync reads it again.
3. **The Details rows draw an info dot beside the label** of each named field (Title, Subtitle, Year, Series, Series number, Publisher, Pages, ISBN, Genres, Description), only where the marker names that field. Pressing it opens the reason in the anchored popup. The server's field names are the keys (`published_year` is the Year row).
4. **One sentence per reason** (`range`, `length`, `circa`, `precision`, `server`) with the field in the heading, worded as the web words it; a reason the app does not know says the `server` sentence.

## Why

Without the dot a reader who sees "1000" on Grimmory and "300 BCE" here has no way to learn that the difference is deliberate and that a sync will not change it.

## Not done

The dot is only on the work's page, not on shelf rows or the work form. A film's fields are never marked: Grimmory is for books.
