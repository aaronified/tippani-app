# ADR-0160: Find dates is started from the phone, and its days are pulled when it ends

- **Status:** Accepted and built. Tested against a fake server; **not verified on a phone, nor against a real server.**

Server 3.25 has a job, `dates`, that asks what each work with a year and no month and day is linked to for the rest of the date
(Tippani ADR-0993). Its web page starts it from Metadata, Works. The owner asked for it in the app.

## Decision

1. **The card heads the list of works** on Details and duplicates (the Gaps tab), where the web has it above its list of works. It is
   drawn whether or not any work lacks something, since a month and day are not among the gaps.
2. **The server does the sweep.** The phone starts it (`POST /jobs`), reads how far it is every two seconds, reads what became of each
   work and draws it in the web's groups, with the web's words. There is no sweep on the phone without a server.
3. **No server, no card.** An unpaired phone, and a server older than 3.25, are drawn nothing. The job names no feature and raised no
   API revision, so the server's release is what tells; a build that names none (`dev`) is taken not to have it.
4. **The phone is synced when the run ends**, and on a later visit where the last run filled a date the phone's copy lacks. A run that
   was being watched is followed after the screen closes, so leaving does not leave the dates behind.
5. **A line opens the phone's copy of its work**, matched by the server's id. A work the phone does not have is a line that does nothing.

## Why not

- **The lines as cards of their own under the card**, as the app's other lists are. The list of works that lack something follows
  directly, and nothing would say where the sweep's lines ended.
- **Drawing the button for every server and saying "no such kind of job".** A button that can only be refused is a broken one.
- **A sweep on the phone for the unpaired.** The server asks by the ids and files it holds; the phone holds few of them.

## Consequences

- A self-built server with no release stamped on it has no card, even where it has the job.
- A run of a large library takes minutes. Closing the app stops the watching, not the run; the next visit shows its list.
