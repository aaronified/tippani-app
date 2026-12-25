# ADR-0146: A change the server turns down is listed on Home, and a Continue listening title is said whole

- **Status:** Accepted and built (issues #360 and #361). Carries out [ADR-0022](ADR-0022-Everything-Reads-Offline-And-Changes-Wait-For-The-Server.md)'s
  "a change the server refuses is dropped and shown" for the changes that had only a line in the app log, and changes
  [ADR-0142](ADR-0142-At-Large-Text-A-Name-Is-Said-Whole-And-A-Word-Is-Not-Broken.md) for one place: a title on Home's Continue listening
  row is said whole at normal text too.

## Decision

1. **A change made offline and then refused is listed on Home**, under the search box: a tag's name, colour or style, a tag deleted, an item
   restored from the bin, a context setting and a rating. Each says what was asked and the server's own reason. It stays, across runs of
   the app, until the reader presses Done. Unpairing clears it.
2. **A message says so as it happens**, on whichever screen the reader is, and points to Home.
3. **A share the server will not note is not listed.** Sharing has already worked, and only the review schedule misses a nudge.
4. **A title on Continue listening takes the lines it needs**, at any text size. Its tile is wider than its cover where a word would be
   broken, or where a long title would make a tall thin column (up to twice the cover, never past the page).

## Why not

- **Only a message.** It goes after a few seconds, and a reader who looked away learns nothing.
- **A note on each screen the change was made on**, as Anthologies has. Tags, the bin and the context settings are far apart and some are
  rarely opened again.
- **A title cut between words with "…".** The reader is choosing what to resume, and two long titles can begin alike.

## Consequences

Anthologies keeps its own note on its own page. A very long title makes Home's row taller. A change queued by an earlier version of the
app has no record of what it was to, and is said in general words.
