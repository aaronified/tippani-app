# ADR-0067: A link wears its provider's mark, and the mark ships with the app

- **Status:** Accepted. The owner's mockup comment, 6 December 2026: real favicons for links in the app; then, 7 December: "Favicons for links."

**Decided.** A link on a work, a person or a character shows the provider's own mark beside its name (`LinkChips`, `lib/detail/link_chips.dart`). The twelve marks are the server website's: IMDb, TMDB, TheTVDB, Letterboxd, IGDB, Wikipedia, Fandom, Wikidata, Wikimedia, Open Library, Google Books and Amazon. They are SVG files in `assets/provider_marks/`, drawn in the surrounding ink so they match the Tabler icons around them. Any other site keeps the plain "opens elsewhere" glyph. A work's links, which were only text in a row, are now also chips under its Details card.

**Why.** A row of links is scanned by site ("the Wikipedia one"), and a mark is read without reading. The website made the same choice, and the phone uses the same files so the two cannot disagree.

**Instead of.** Fetching each site's `favicon.ico`: it makes the app contact a third party for every link a reader pastes, which this app does not do (the same reason the website vendored its marks). Drawing each in its brand colour: a dozen brand hues in one list is louder than the list.

**Costs.**

- Twelve sites have a mark; every other address shows the plain glyph, and a new provider needs a file and an entry in `LinkMark.known` and in the provider table in `lib/people/people_service.dart`.
- Ten marks are from Simple Icons (CC0). Amazon is the letterform from Font Awesome Free 6.7.2 (CC BY 4.0, modified: the smile removed), credited in the README. TheTVDB's was supplied by hand with the website's design pack. The website's `docs/wiki/Provider-marks.md` records each origin.
