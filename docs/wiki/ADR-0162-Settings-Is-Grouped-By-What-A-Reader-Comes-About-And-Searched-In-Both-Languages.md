# ADR-0162: Settings is grouped by what a reader comes about, and searched in both languages

- **Status:** Accepted and built. Tested in widget tests; **not verified on a phone.**

The owner's goal for the redesign: *"when user has a concern, they can identify the right settings or option there in a jiffy"*, with the
most used things on a card of their own at the top, and less needless nesting. Of the search they approved: *"Settings search should do
fts5 and also common synonyms in both bengali and english. Otherwise, build. Make sure that the theme blends with the rest of the app."*

**Decided.**

1. **The first screen** (`lib/screens/settings_screen.dart`) is the server's card; three cards of tiles, Library tools, Listening, and
   Reading and review, each tile going straight to its thing and each card to its page; then Look and language, Connections, Account and
   alerts, Backup, updates and help, and Server admin. The pages are in `lib/screens/settings/`. Look and Materials are one page. Find dates
   is under Library tools, Missing details.
2. **Every control keeps its behaviour and its availability rule.** Only where it stands changed. A row that needs pairing or a newer server
   is greyed or left out as before.
3. **One list says where each setting is** (`lib/screens/settings/catalogue.dart`): its token, its page, how to open it and the row to light.
   It offers only what this phone, account and server have, so the search never finds a row that is not there.
4. **The search is SQLite's FTS5 over that list, on the phone** (`lib/settings/settings_search.dart`), in a database in memory made when the
   reader first searches and again when the connection changes. Each setting is indexed by its English words, its Bengali words and the words
   in `assets/search/settings_synonyms.json`, so either language finds it whatever the app's language. The tokenizer is
   `unicode61` with the categories `L* M* N* Co`: by default a Bengali word splits at its vowel signs. Every term is quoted and matched as
   a prefix, so nothing typed is read as FTS syntax. Both spellings of য়, ড় and ঢ় and the zero-width joiners are made one on both sides.
   Where SQLite has no FTS5 the same words are matched by hand, as the library's search falls back.
5. **The Downloads tab is Listen**: Browse audiobooks, Listening history and Bookmarks over the books on the phone, since listening settings
   are in Settings now and these are not settings.
6. **The server's messages name the app's pages.** The server and the words carried over from it send a reader to the web's pages
   ("Metadata › Sources", later "Settings › Connections"). `serverWords` knows a sentence by either and says the app's place.

**Why.** Seven groups named for kinds of thing ("Preferences", "Look", "About and updates") asked the reader to know how the app is built.
Rows stood two and three pages down while the first screen held seven lines. Not taken: the web's grouping copied whole, since the phone has
things the web has not (the player, the car, downloads, the paired server); the trigram tokenizer, which cannot match a two-letter word such
as রং; and a list of words in Dart, which would not be one file the web and the app can share.

**Consequences.**

- A new setting is added to its page and to the catalogue, with words for it in `settings_synonyms.json` where its name is not what a reader
  would type. `test/settings/settings_search_test.dart` holds every problem chip to its setting in both languages.
- A row the search opens wraps itself in `Marked` with the catalogue's id.
