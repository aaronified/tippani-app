# ADR-0124: The player names the book and closes from its own row, and an amount of time is written one way

- **Status:** Accepted and built. Departs from [Plan-Listen](Plan-Listen.md)'s copy of the Audiobookshelf app in three places: the
  title line, where "Close player" lives, and the jump labels. Review findings F-060 (issue #293: "book title never shown as text on the
  player", "Close the player hidden in the settings sheet"; direction "surface the title and close") and F-059 (issue #292: "99:59:59",
  "12 h 0 min", "10s", "90 s" all in use; direction "one time and place format").

## Decision

1. **The book's title is the line under the cover.** It was the chapter's title, as in the official app, so a book with chapters never
   showed its own name as text anywhere on the player: the reader saw "Chapter the Forty-Second, In Wh…" and had to recognise the cover.
   The chapter playing now sits between the two times over the main bar, where the eye already reads how far into it the book is, and
   scrolls when it is too long, as the title does.
2. **Close is on the player's top row**, a cross beside the menu, and no longer an item at the foot of the player's settings sheet. It
   does what the mini player's cross does (`close`, [ADR-0081](ADR-0081-The-Mini-Player-Can-Be-Closed-And-Every-Page-Ends-Above-It.md)).
   The chevron's name said "Close the player" while it only shrank the player to the mini player; it now says "Shrink to the mini player",
   so the two buttons say what each does.
3. **An amount of time is written one way; a place in the book another.** A place (elapsed, remaining, a bookmark's time) is a clock
   reading, `1:05:09`. An amount (a book's length, a jump, the sleep timer's countdown, a portion's length) goes through `spanWords`
   (`lib/screens/listen/listen_format.dart`): `45 s` below two minutes, `5 min` below an hour, then `2 h 5 min`, or `12 h` on the hour,
   never "0 h" or "0 min". The units are the app's words, so Bengali reads সে., মিনিট and ঘণ্টা. The jump labels were "10s" and "5m"
   because the official app writes them so; one way across the app outranks copying it there.

## What is not changed

- Free-text locations ("p. 157", "1000", "00:42:17") print as the reader typed them: they are the reader's words, not a time the app
  formats.
- The Checks proposal buttons take the server's two strings, "Use this time" and "Use this location", as the web app does.
- A portion's length keeps a clock reading from two minutes up, because a portion is tuned to the second and "3 min" would hide that.

## Costs

"10 s" under a jump glyph is a character wider than "10s". The player's layout now differs from the official app's in the title line,
which a reader moving from that app will notice once.
