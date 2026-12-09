# ADR-0074: The Library and the Catalogue filter by form, state, era and rating

- **Status:** Accepted. The owner, 9 December 2026: "we need a better board screen for library and catalogue ... multiple different easy to access and visually stunning filters, for book file type (annotation only books will not have any file type, and audio types will have audio pill), reading status, era, rating ... Right now it is really hard to discover books." After the mockup (Library Filters, with four rounds of changes) the owner said: "The mockup is mostly done. Use it as the direction and build it in the app." This builds the screens. It does not change [ADR-0072](ADR-0072-A-Library-Of-Ten-Thousand-Works-Is-Read-Once-And-Written-In-Pages.md): the filters read the one shared list of works and the edition sets already read for the rows.

## Decided

1. **Both screens, one set of filters.** The Library screen is books; the Catalogue screen is films, shows and games (`LibrarySection.books` and `.catalogue`). Both get the same parts. The mockup's "Library / Catalogue" switch came from a wrong guess about what the Catalogue is, and is not built. The Quotes board keeps its own chips.
2. **Four filters, and a fifth for the Catalogue.** File type (Library only), Kind (Catalogue only: film, show, game), where the reader is, era, and rating. Within one filter the choices add (audio or a book file); between filters they narrow. The logic is `WorkFilters` in `lib/library/work_filters.dart`: pure Dart, with no widgets, so it is tested alone.
3. **Era is the work's own year, in seven steps:** ancient (to 499), medieval (500 to 1499), early modern (1500 to 1799), the 1800s, to 1949, 1950 to 1999, and 2000 on, with a separate "No year" for a work with none. It uses the year Tippani already holds. The other reading, the era a story is set in, has no source.
4. **State is the shelf's five states.** A work is in its book's state, and also in its audiobook's where the audiobook has been started. A book left untouched while its audiobook is being listened to is "reading" only, not "not started". Reading, watching and playing are one state, worded by the screen.
5. **Rating is Tippani's own half-star rating**, as buttons (3.0, 3.5, 4.0, 4.5 and up) and "No rating". The owner's decision on 9 December 2026 is that Tippani's rating is final, inherits Grimmory's or Audiobookshelf's value where Tippani has none, and has a book rating and an audiobook rating that each sync both ways with their source. **That is not built here:** the phone keeps the rating on the phone only, and the server has no field for either. `WorkFilters.ratingOf` is the one place a work's rating is read, so inheritance and the Book / Audio choice change that one function and add a facet value later. Nothing is faked in the meantime.
6. **File type is what the phone knows:** Audio (an audiobook edition on a source), Book file (a book edition), and Notes only (no edition at all). The mockup's extension pills (EPUB, PDF, CBZ, MOBI) need the file's extension, which no source gives the phone yet; the Grimmory sync fills it. Until then the chips under each title keep saying Audiobook, Book file and Quotes only, as they did.
7. **Status is a bar under the cover, never over it** ([Tippani ADR-0109](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0109-Shelf-Status-Is-Drawn-As-A-Colour-Bar-Under-The-Artwork-Never-A.md)): `WorkStatusBar`, blue and filled to the progress while in flight, solid green, red or amber when settled, a plain line when not started, with its words for screen readers. It replaces the badge the cover wall drew over the artwork, and is added under the cover in the list.
8. **How it is reached.** A row of **lenses** at the top (Reading now, Audiobooks, Notes only, Well rated and unread, Ancient and medieval; for the Catalogue Watching now, Not started yet, Highly rated) that set the filters in one press and clear them on the next; a **dock** of buttons (Filters, then one for each filter) that open the sheet at that filter, with a number when a choice is made; one **sheet** with every filter, whose button says how many works it gives; and a **strip** under them with the count, a chip for each choice and Clear all. The strip and Clear all show whenever anything is chosen, so a short list never looks like a missing library. A lens is on while the filters equal its own.
9. **Counts say what a press would give.** Each button shows the works it would give with the other filters applied and its own filter's choices set aside, so a button never leads to a surprise. All counts come from one pass over the works.
10. **The choice is kept per screen** (the Library and the Catalogue each), with the screen's other choices. A choice made on the old row of state chips (All, In progress, Not started, Paused, Finished, Abandoned) is read as a choice of state the first time, so nothing the reader set is lost. The filters combine with the search box.

## Not built, and why

- **More filters** (author, series, genre, tag, language, source, added): shown in the mockup as a sketch. Author and tag are already in the search box as `by:` and `tag:`. The rest are for a later pass.
- **The Book / Audio rating choice and inherited ratings:** need the server fields and the Grimmory sync (decision 5).
- **Extension pills:** need the Grimmory sync (decision 6).
- **Lenses of the reader's own:** the five a screen has are fixed.
- **Bengali** words for the new tokens were written by me and are not reviewed.

## Instead of

- A menu per field, as Audiobookshelf and Grimmory do: it hides which filters are set and shows no counts.
- A slider for era: bars show where the works are, and a tap is easier than a drag on a phone.
