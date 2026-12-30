# ADR-0164: The reader says which person a shared name means

- **Status:** Accepted and built. Tested in widget tests and against the fake server; **not verified on a phone.** The server's half is its
  ADR-0995.

The owner, over a person the lookups could not find: *"This exists, but the lookup is inable to find this."* And on what to do when it cannot
tell: *"Then just let the user select, no? The pending choices can live somewhere in the checks."*

A lookup by name used to guess among namesakes: for an author, the one with the most works. A quote by a name several people carry was filled
with whoever wrote most.

**Decided.**

1. **A question is asked when two or more different people carry the name and nothing in the library settles which.** The same person found in
   two sources counts once, joined by an id one source gives for the other. A film's or game's cast already names the person, and a person whose
   works hold one of the reader's works is taken. Nobody is picked for being the most published.
   - **A bare record is not another person.** A candidate is *identified* when it has a Wikidata id, a birth, death or founding year, a picture,
     a description or a biography; otherwise it is a name and some titles. Catalogues keep many such copies of well-known authors. Where anybody
     of the name is identified, a bare record is neither offered nor counted, unless it holds one of the reader's works credited to the name, and
     then it is only offered: a bare record is never taken over an identified namesake without asking.
   - **A record with no Wikidata id whose years agree with exactly one namesake's is that person**, and is joined to them: a second entry that says only
     "died 1941" is the poet who died then.
   - One person left is filled in. Otherwise the reader's works settle it when exactly one identified person holds one, or, where nobody is
     identified, exactly one record does.
   - **A speaker whom Open Library and Wikidata call nobody exactly** is looked for on TMDB, where there is a key, among the people of
     exactly that name: one is taken, several are asked about, and a near name is nobody, one result or not. Near names from the other two do
     not stop the asking, and an exact one from TMDB stands over them. A Wikidata item TMDB names for such a person comes with them, so its
     signature and article are not lost.
2. **While a question waits, or was answered "None of these", nothing is filled from a lookup by name**, and the sources are not asked again.
   A source that answers "too busy" (429 or 503) is asked again, twice at most, after the wait it names (a second where it names none), so one
   busy second does not fail the whole lookup. One asking for more than five seconds is not asked again: asking sooner than asked would only
   be refused twice more.
3. **The questions are the People tab of Import and checks**, with a count. The chooser shows the reader's own work that names the person, and
   for each person the names, years, a line about them, a picture in a circle, a signature, at most five works and the sources. The answers
   are one of them, "None of these", a pasted link, or the cross, which leaves it waiting. Three of the reader's works show, with a button for
   the rest, each with its count and one quote; an actor's are the lines said by the parts the cast gives them. A studio's or publisher's refused link names only
   Wikipedia and Wikidata. An answer waiting on the phone to be sent is not asked for again.
   - **A list of works is headed by what it holds**, not by the role: IGDB's are games, a publisher's included, TMDB's are what somebody is
     known for, a speaker's included, and Open Library's are books.
   - **A count of works never adds sources up**, since a book two of them list is one book. It is the different titles where every record listed
     all it counts, and otherwise the largest count; Wikidata's "notable works" are never all of them.
   - **A studio or a publisher is called a company**: the record's button and waiting line, the chooser's words and a refused link, in the
     server's words for it. The record is a company where a credit or a role of it is a studio's or a publisher's (a game's director is its
     studio).
4. **"Not this person?" on a person's page** asks for everybody of the name again, for a record that already says who it is too. About somebody
   already identified it is only looking: the question is in no list, stops no lookup and is gone when the reader closes it with the cross. A
   question that was already waiting goes on waiting, and a "None of these" already given stands. Where choosing would write over a biography or
   years, the chooser says so above the options, because nothing records whether the reader typed them; and "None of these" about a record that
   already holds something says it was kept, not left blank.
5. **A look-up the reader pressed opens the chooser at once.** One made while a screen draws never pops up. A bulk fetch says how many names
   need them and offers the way there.
6. **The phone applies the same rule when it looks things up itself** (`lib/lookup/`, [ADR-0157](ADR-0157-The-Phone-Looks-Up-People-And-Casts-Itself-When-No-Server-Can.md)),
   keeps its own questions and "None of these" answers in one file, and lists them beside the server's. An answer given on the phone is given to
   the server when it can be, as a link to the person picked; an answer given to the server is remembered by the phone. A name the server has
   identified is dropped from the phone's list.
   - **A chosen person takes the place of everything fetched** about whoever was there, down to what they have nothing of, until the server has
     the answer, so a page never mixes two people. What the reader uploaded, a link recorded as theirs or not recorded at all, and whatever they
     change on the record after choosing, stay. Nothing records who wrote a biography or years, so those are replaced; the one exception is a
     record that names no identity and about which the phone had looked nothing up, where only the gaps are filled.
7. **A server without the `person-choices` feature is left as it was**: no tab unless the phone has questions of its own, no "Not this
   person?", and none of the new routes is called.

**Rejected.** Offering every record that carries the name: a well-known author with eight empty catalogue copies became a question of nine
options. Guessing that two records are one person from their titles. A list kept only by the server: the app looks people up with no server, and would have gone on guessing there. Sending the
phone's picked option to the server as its number: the two searches need not offer the same people in the same order, so a link is sent.

**Not done.** A company picked on the phone that only IGDB knows has no link the server can read, so what was found fills the record's empty
fields like any other lookup. The phone does not keep the ids a cast gives its actors, so it settles an actor by their works. Its
works keep no translator or editor, so a question about one shows no work of the reader's and is never settled by one. A quote on the phone
names who is speaking and not the actor, so an actor's count is of the quotes their cast parts say.
