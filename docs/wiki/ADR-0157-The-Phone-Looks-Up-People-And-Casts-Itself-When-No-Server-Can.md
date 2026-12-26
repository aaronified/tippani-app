# ADR-0157: The phone looks up people and casts itself when no server can

- **Status:** Accepted and built (third and last stage of issue #434): people, studios and publishers, their portraits and signatures, casts and
  character art. Tested against a fake HTTP client; **not verified on a phone, nor against a live supplier.**

The owner, 26 December 2026, asked which lookups the app should make itself: *"Everything possible."*
[ADR-0156](ADR-0156-The-Phone-Looks-Up-Works-And-Covers-Itself-When-No-Server-Can.md) did works and covers; this does what was left.

## Decision

The rule is ADR-0156's: a server that answers does the looking and has the last word; the phone looks when there is no server, or the server
cannot be reached or fails.

### Casts (films, shows and games)

1. Linking a work, and Fetch metadata, take the cast with the record. TheTVDB and TMDB list actors and characters; a game's voices are
   Wikidata's, by the IGDB short name, and where Wikidata has none, Fetch metadata takes a game's characters from its Fandom wiki.
2. **Fetch cast from TheTVDB** and **Fetch cast from IMDb** on a work's page work with no server.
3. **A list found on the phone is only added to the one held.** No row is removed, renamed or doubled; a row only takes a picture it lacked.
4. Portraits and character art are downloaded to the phone (TMDB's small size, at most 45 seconds a cast), and a chip and a character's page draw
   them.
5. For a work the server has, the list is sent with the writes that wait, to `/metadata/reverify/apply`, where the server merges it by its own
   rules, the ones its own fetch follows: a row the reader typed keeps its names, a row they removed stays removed, and a row a source listed
   before that the new list lacks goes. A work first sent at a sync takes the phone's list with it.
   While a list waits, the phone keeps showing its own. The server's list keeps the phone's picture on a row it has no picture for yet, and an
   empty list of the server's does not wipe one the phone looked up.

### People

1. On a person's page, **Look up portrait and details** and **Look up a signature** fall back to the phone. With no server the page offers both,
   and **Discard what this phone looked up**.
2. The role decides the source, as on the server: an actor or director is TMDB's (needs its key); a studio or publisher is IGDB's company of
   exactly that name (needs its keys); an author, translator, editor or speaker is Open Library's, namesakes told apart by the books in the
   library, with Wikipedia and Wikidata for what it lacks. A signature is found only the Open Library way. A speaker Open Library does not know
   is linked from TMDB when there is a key.
3. **What is found is kept on the phone by name** (`kept_people.json`), and shown until the server has it. At the next sync it is filed on the
   record of that name, made if there is none (the server finds or creates, so sending twice makes one record), **into empty fields only**: a bio,
   a year, a portrait or a signature the record has is left alone, and only a link to a source it has no link for is added. What the server
   refuses is listed on Home with the other refused changes.
4. A portrait, signature or field the reader sets or clears discards what the phone had found for it.

## What is looked up where

| The server's lookup | On the phone |
|---|---|
| Cast with a film's or show's record (TheTVDB, TMDB) and in its check | Yes |
| Cast of a game (Wikidata voices; Fandom characters in a check) | Yes |
| Fetch cast from TheTVDB, from IMDb | Yes |
| Character art and actor portraits of a fetched cast | Yes, downloaded to the phone |
| A person's portrait, bio, years and links: author, actor, director, studio, publisher | Yes |
| A person's signature (Wikidata) | Yes |
| A speaker's links (TMDB) | Yes |
| A book's cast | No: the server has no source for one either; it lists the characters its quotes name |
| A character's details | No: the server has no lookup for them; they are typed |
| Searching for a picture of a person or character | No: the app has no screen for it; a picture is chosen from the phone, a link or a cast |
| Fetch missing over the whole People console | No: a server job over the server's records |
| Downloading a cast's art on the server (`/cast/art`), remapping speakers | No: the app never asks them |
| The selection's Wikipedia and Fandom lookup on the dictionary sheet | No: it is not part of issue #434 |

## Why not

- **Writing what the phone found straight into person records on the phone.** The phone holds none; a person's record is the server's, and a copy
  would need the conflict rules that works and quotes have.
- **Sending a person's found fields as the lookup is made, and only then.** With the server out of reach it would be lost.
- **Replacing the server's cast with the phone's.** The server merges, so what a reader did there survives.

## Consequences

- What was looked up about people, and the pictures, live on this phone until sent: a phone-only copy is not in the backup file, and unpairing
  clears it.
- A work a sync links to a copy the server already had takes the server's cast where the server has one.
- Pictures on a cast row stay the phone's until the server downloads its own.
- A supplier that changes its answer now needs a fix in two places.
