# ADR-0159: A fetch, a lookup and a sync say what came of them, in one set of words

- **Status:** Accepted and built (issues #454 and #456). Tested against a fake server; **not verified on a phone.**

The owner, 26 December 2026: *"The app is saying \"fetched what the server could\", which is as vague as it gets. It should say whether it has
fetched, failed, or synced or failed to sync."*

## Decision

1. Every fetch, lookup or sync the reader starts ends in one of: **Fetched: ...** (naming what was filled), **Nothing new found**,
   **Couldn't fetch: why**, **Synced**, or **Couldn't sync: why** (with **kept on this phone** where the reader's changes still wait there).
2. The words are built in `lib/widgets/outcome.dart`. A screen passes in what was filled or why not.
3. **What was filled is found by comparing before and after**, since the server answers a fetch with the whole record. A person is read
   from the server before the fetch; on the phone, the page as drawn before and after. A picture this phone downloads counts only where
   there was none, because every download is kept under a new name.
4. **Why** is a sentence already written for the reader. An exception's own text is never shown.
5. A sync the server runs as a job (Audiobookshelf, Grimmory) says "Sync started", then is followed every two seconds while the screen is
   open and the server says it is running, and ends in Synced or Couldn't sync. Where the server shows no run, it stays at "Sync started".
6. A job over a whole library that the reader is not waiting for (fill all, fetch covers, fetch everyone) says it has started, since that is
   all that has happened.

**The KOReader Shelf button is not drawn with no server** (A-310), where ADR-0098 §5 drew it greyed with "The server keeps this. Pair the
phone to change it." The server keeps the shelves, so with none set up there is nothing the button can do, and the work's page says nothing
of a server the reader does not have. A work a paired phone has not synced still shows it greyed and says to sync.

## Why not

- **A sentence per screen.** It is how the messages came to differ, and to say "done" over a fetch that filled nothing.
- **Trusting the server's answer as success.** It answers 200 with the record when it found nothing.
- **Polling until a job over the whole library ends.** It can run for many minutes, and Jobs already shows it.

## Consequences

- A person's fetch costs one more request, the read before it.
- A search with no results (a cover, a source, a title) keeps its own words, which name what was looked for.
