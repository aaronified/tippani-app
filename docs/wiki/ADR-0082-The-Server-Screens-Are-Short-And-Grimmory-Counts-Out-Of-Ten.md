# ADR-0082: The server screens are short, and Grimmory counts out of ten

- **Status:** Accepted. The owner, 10 December 2026: "In the server settings pages, make the texts concise and do not overwhelm the user with so much text." And, after confirming that Grimmory's stars are ten: "grimmory stars are confirmed to be 10. Why do we still have an option for that?"

**Decided.**

- **No scale to choose.** The Grimmory screen no longer has the Not set / 5 stars / 10 points chooser, its heading or its two explanations. Grimmory counts its own rating out of 10, and Tippani's half stars map one to one onto it (4 and a half stars is 9). The screen keeps one switch, "Send ratings and reading state", and one line, "Audiobook ratings stay in Tippani."
- **The app sends no scale.** `saveSettings` takes only `push`. The status still carries `rating_scale` and `rating_words`, which the app reads and ignores, so an older server and a newer one both work. The server side (a separate change) always counts out of 10 and ignores a scale from an older app.
- **Short texts on every server screen.** Grimmory (including the database section), Audiobookshelf, the Tippani connect and pairing screens, the speech models, the address form and the Servers and sync rows. The rules, which the strings now follow:
  - A screen has at most one short intro line, or none.
  - Field labels are one or two words ("Admin name", not "Administrator name").
  - A line under a field stays only where it stops a real mistake. The address form keeps one: "Paste a whole address to fill the port and switch." The database address, the phone's name and the speech-model disk notes lost theirs, or were cut to one short sentence.
  - A row's subtitle says what it is in a few words ("Speech models for phones").
  - The connected card states its one fact ("Synced 5 min ago · 12 linked, 3 missing").
  - Error messages that say what went wrong or what to do stay, in fewer words. The server's own words (a failed sync, a failed database setup, the `DROP USER` statement) are shown as the server gives them.
  - Paragraphs that explained what a button does, or repeated what a field is called, were deleted.
- **Words on the screens, before and after** (English, counting every string of each screen): Grimmory 503 to 176, Audiobookshelf 188 to 108, speech models 209 to 108, pairing 123 to 69, connecting 160 to 102, the address form 72 to 60. Together 1,255 to 623.
- Strings that no longer have a place were deleted: the scale labels and notes, the Ratings heading, the database address help, the "password cleared" line, the "still goes through the API" line and the phone-name help. The Bengali is written shorter too and is unreviewed.

**Why.** Each screen asked the reader to read a paragraph before the first field. The reader is setting up a connection they chose, so they need the field names and what went wrong, and little else. The scale chooser asked a question whose answer is fixed.

**Costs.** Some explanations the reader may have wanted are gone: why the password is cleared, that Tippani never writes to Grimmory's tables, what the read-only login is. They are in the wiki and the ADRs (ADR-0964 in the server's wiki and ADR-0077 here), which is where the reasons live. The turn-off sheet no longer shows the `DROP USER` statement before the choice; it shows the server's statement once the login is left in place.
