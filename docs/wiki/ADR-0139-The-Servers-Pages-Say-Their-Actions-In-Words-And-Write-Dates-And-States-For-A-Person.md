# ADR-0139: The server's pages say their actions in words, and write dates and states for a person

- **Status:** Accepted and built. A review of Jobs, Server backup, KOReader and Readest, the two logs, Library folders, Metadata sources,
  Backup and restore and What's new (issue #338) found bare glyphs for actions that change the server, machine dates, states that read as
  done, and headings in several styles.

## Decision

1. **An action on the server's things is a word.** Remove (a folder), Test and Test all (metadata sources), Clear the log. A tooltip keeps
   the longer name where there is one.
2. **A job's state has its own colour**: failed and interrupted the danger red, done the app's green, waiting the tertiary container,
   running the accent, anything else grey. One filled square stops one job or all of them, and Stop every job is on the Now tab only.
3. **Server backup says "encrypted"**, not "sealed", as sentences, and writes one date form on the card and in the question.
4. **KOReader and Readest is cards**: the choice of reader, three numbered steps, what the server has heard (each "Done" or "Not yet"),
   the devices, the folder, and Readest last with a tonal button, so one filled button leads.
5. **Rebuild the search index is on Server administration**, under its own heading. It has nothing to do with metadata sources.
6. **The server's log** uses the app's search pill and share arrow, names levels as the web does, and stamps lines with the phone's clock
   under the day. Copy and Share keep the full UTC stamps, which compare across machines.
7. **A phone backup is listed by date and size**, and says what it keeps: the library and the server address.

## Why not

- **Deleting a phone backup copy.** The app keeps ten and drops the oldest. Deleting one by hand is a new feature, left for its own change.
- **The server log's search in the title bar**, as Tags and People have it. The screen's chips and lines stand under it, and it has stood
  there since the screen was made; it now wears the same pill.
