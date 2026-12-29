# ADR-0164: The reader says which person a shared name means

- **Status:** Accepted and built. Tested in widget tests and against the fake server; **not verified on a phone.** The server's half is its
  ADR-0995.

The owner, over a person the lookups could not find: *"This exists, but the lookup is inable to find this."* And on what to do when it cannot
tell: *"Then just let the user select, no? The pending choices can live somewhere in the checks."*

A lookup by name used to guess among namesakes: for an author, the one with the most works. A quote by a name several people carry was filled
with whoever wrote most.

**Decided.**

1. **A question is asked when two or more different people carry the name and nothing in the library settles which.** The same person found in
   two sources counts once, joined only by an id one source gives for the other. A film's or game's cast already names the person, and a
   person whose works hold one of the reader's works is taken. Nobody is picked for being the most published.
2. **While a question waits, or was answered "None of these", nothing is filled from a lookup by name**, and the sources are not asked again.
3. **The questions are the People tab of Import and checks**, with a count. The chooser shows the reader's own work that names the person, and
   for each person the names, years, a line about them, a picture in a circle, a signature, at most five works and the sources. The answers
   are one of them, "None of these", a pasted link, or the cross, which leaves it waiting.
4. **"Not this person?" on a person's page** asks for everybody of the name again, for a record that already says who it is too.
5. **A look-up the reader pressed opens the chooser at once.** One made while a screen draws never pops up. A bulk fetch says how many names
   need them and offers the way there.
6. **The phone applies the same rule when it looks things up itself** (`lib/lookup/`, [ADR-0157](ADR-0157-The-Phone-Looks-Up-People-And-Casts-Itself-When-No-Server-Can.md)),
   keeps its own questions and "None of these" answers in one file, and lists them beside the server's. An answer given on the phone is given to
   the server when it can be, as a link to the person picked; an answer given to the server is remembered by the phone. A name the server has
   identified is dropped from the phone's list.
7. **A server without the `person-choices` feature is left as it was**: no tab unless the phone has questions of its own, no "Not this
   person?", and none of the new routes is called.

**Rejected.** A list kept only by the server: the app looks people up with no server, and would have gone on guessing there. Sending the
phone's picked option to the server as its number: the two searches need not offer the same people in the same order, so a link is sent.

**Not done.** A company picked on the phone that only IGDB knows has no link the server can read, so what was found fills the record's empty
fields like any other lookup. The phone does not keep the ids a cast gives its actors, so it settles an actor by their works. Its
works keep no translator or editor, so a question about one shows no work of the reader's and is never settled by one.
