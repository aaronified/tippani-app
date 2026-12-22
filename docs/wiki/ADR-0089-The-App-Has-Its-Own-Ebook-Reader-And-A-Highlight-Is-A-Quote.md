# ADR-0089: The app has its own ebook reader, and a highlight is a quote

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted. First part built: opening and reading a downloaded book, with highlights, notes, contents, search and page settings. The rest of the plan is listed below and is not built. **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**
- **Reverses:** the server's ADR-0010, "no built-in reader". The owner, 11 December 2026: "we need a world class ebook reader. Check readest", then "Okay, do it. Must have all readest functionality".

**What was decided.**

1. A downloaded book opens in the app (ADR-0087's tile). The page that draws it is [foliate-js](https://github.com/johnfactotum/foliate-js), run in a WebView; the chrome, the sheets and every mark are Flutter. The Readest fork of foliate-js (MIT) is vendored in `assets/reader/` with its commit in `FOLIATE-COMMIT` and its licence beside it. No Readest application code is copied: Readest is AGPL-3.0, and what the app takes from it is the engine's fork and the list of what a reader should do.
2. A WebView cannot load an ES module, or a book, from an asset or a file address, so `ReaderServer` serves both from the loopback (`127.0.0.1`, a port the system picks). The book is under a path of random letters and is served with byte ranges; the page and the engine come from the app's assets.
3. **A highlight is a quote of the work.** Selecting a passage and pressing a colour makes a quote whose location is the passage's place in the book (an EPUB CFI), with the colour, the chapter and an optional note. It appears everywhere quotes do, syncs like any quote, and is drawn again in the book whenever it is opened. Deleting the mark deletes the quote.
4. Where the reader was is kept on the phone for each book and format, and how the page is set (theme, text size, line spacing, margins, font, pages or scroll, justify, hyphenation, animation) is kept for all books.

**Formats.** The engine reads EPUB, MOBI, AZW3/KF8, FB2, CBZ and PDF. EPUB is the one built and tested end to end; the others open through the same screen and have not been exercised on a phone.

**What is not built yet, and so is not claimed.** Dictionary and Wikipedia look-up, translation of a selection, read-aloud and read-along with an audiobook, a reading ruler, paragraph mode and speed reading, bookmarks as their own kind of mark, progress sync to the server and KOReader, and keeping the screen awake. Each becomes its own change. (Most were built afterwards; the amendments below say which, and what still is not: the ebook following an audiobook's place.)

**How it is tested.** `test_js/reader/` drives the engine in a real browser against a small EPUB (open, page, contents, search, marks, selection, tap zones) with `TIPPANI_BROWSER=chrome node --test test_js/reader/reader.test.mjs`. The Dart tests cover the controller (a highlight becomes a quote with its place, a reopened book returns to its page) and the server (module types, byte ranges, the token). Nothing here has yet been run on a phone's WebView.

**Amended 11 December 2026: the page draws its own selection, and there is a Notes list.** The owner, over a phone's first run: the Android menu (Translate, Copy, Select all) opened when a passage was highlighted, there was no list of the saved notes, and the settings sheet looked unfinished.

- A WebView offers no way to switch off the system's selection menu, so the book's text is made unselectable and the page selects for itself. Holding a word picks it, dragging after the hold takes more, and two handles (drawn by the page) move either end. The range is painted with the CSS highlight API and reported to the screen as before, so no native selection ever exists to raise the menu. The screen's own bar sits over the selection: a dot for every colour category the reader has not hidden (so pressing one highlights in it), then Note, Copy, Share and Search.
- **Notes** (bottom bar) lists every quote of the work, wherever it was saved from, filterable by colour. A quote with no place in a book (saved from the web, the scanner or another reader) is searched for by its first words in the open edition, the same search the contexts use; where it is found it is drawn on the page and opens the book at it, where it is not it says so. Nothing is written back to the quote.
- The chrome follows: title and chapter on top, the reading position, and Contents, Search, Notes and Settings along the bottom; the settings sheet is grouped (page colour, text, page) with the value beside each slider.

Tested in `test_js/reader/` (a hold selects, a drag extends, a handle moves an end, a double press selects nothing natively, a saved passage is found by its words) and in `test/reader/` (the notes list, its filter, opening, deleting, locating). Still not run on a phone.

## Amendment: read aloud, translate and a screen that stays on (11 December 2026)

The owner: *"Plug the gaps compared to Readest. Translation and read aloud will be phone's native services."* So neither is built into the app. **Read aloud** asks the page for the text in view (`pageText`, answered as a `page-text` message, with a line break where a heading or paragraph ends so a voice does not say "HarbourThe"), speaks it through the phone's text-to-speech service (the same `Speaker` the quote screens use), turns the page and asks again, until it is pressed again or a page repeats (the last one). **Translate** hands the selected passage to Android's text-processing intent, the door the system text menu uses, so the phone's own translation app opens; the app sends nothing itself. **Keep awake** is the window's keep-screen-on flag while a reader is open. Not built here: foliate's own `tts.js` (sentence highlighting while reading), which is the next step for read aloud.

## Amendment: saved looks (11 December 2026)

From Kobalt's text presets. The reading settings begin with **Saved looks**: *Save this look* names the current theme, size, font, spacing and switches, a chip applies it in one press, and its cross deletes it. They are kept on the phone (`ReaderMemory`, one list of name and style); a look that names a font the phone no longer has falls back to the book's own, as any style does. Not synced to the server: nothing else about the reader's style is.

## Amendment: go to a printed page (11 December 2026)

From Kobalt's go-to-printed-page. A book that carries its own page numbers (an EPUB page-list) gets a *Go to page* field above the Contents list; the page asks `goToPage(label)`, matching the label case-blind, and answers `go-to-page` with whether it found one. A page the book does not have is said so in the field and nothing moves. A book with no page-list does not show the field, because there is nothing to match against; the percentage is the only address it has.

## Amendment: a reading ruler (11 December 2026)

From Readest's reading ruler. A switch in the reading settings dims the page above and below a band of about three lines (sized from the font size and line height); a handle on the page's right edge moves the band. The dim lets touches through, so the page still turns and selects with it on. It is drawn by the app over the page, not by the page, so it follows no text: the reader moves it. The choice is part of the reader's style and so of a saved look. Not covered by a test of the drawing (the page is a WebView); the switch and its persistence are.

## Amendment: a tapped quote, and tap zones that can be off (11 December 2026)

Tapping a marked passage opens it: the page puts the two handles at its ends (`showMark`), a drag changes the extent, and only Save writes the new words and place to the quote. The pencil opens the app's own quote form, the same one the library uses, so editing is not rebuilt in the reader. The page decides whether a tap landed on a mark before it reports a page tap, so a tap on a quote never turns the page. The Notes list draws the app's `QuoteTile` and `QuoteMenu` (without the work's header) for the same reason. A quote saved from elsewhere is found by its first words and its last, and marked between them. The tap zones have a switch: off, a tap only shows or hides the bars; it stays on, with a message, while the book is not yet open, because nothing else would turn the page.

## Amendment: speed reading, text weight, a one-hand zone (11 December 2026)

Speed reading (from Readest's RSVP) asks the page for its text, shows each word in the middle of the screen at the chosen pace (longer words and sentence ends are held a little longer), turns the page and reads on until stopped or the book ends. The pace is `wpm` in the reading style, 100 to 900. A text-weight slider writes a CSS `font-weight` for body text (0 leaves the book's own). The `one` tap zone gives the right 40% to forward, the left 25% to back and the middle to the bars, for a phone held in one hand.

## Amendment: paragraph mode, read-along and highlight on select (12 December 2026)

The owner, on the list of what was not built: *"Why did you stop? Build all"*.

- **Paragraph mode** (`paragraph` in the reading style, so a saved look carries it). The page lights one block of text and dims every other one; a block is a *leaf* (a block with no block inside it), because opacity multiplies down a tree and a dimmed quotation around a paragraph would hold the paragraph down. `paragraphStep(±1)` moves the light and, when it runs past the page, turns it and lights the first (or, going back, the last) paragraph there. The tap zones call it instead of turning the page while the mode is on; the middle still brings the bars.
- **Read-along.** Reading aloud now speaks a sentence at a time (`sentencesOf`: a line never runs into the next, and a fragment like "Mr." is joined to the one after it) and asks the page to paint each as it is said (`along`). It is the CSS highlight API, like the selection, so nothing is saved and the book is untouched. Each sentence is looked for after the last one found, so a line the section says twice is the right one. The cost is a short pause between sentences, which the phone's speech service makes between utterances. It is not word-by-word: Android's service gives no word positions to the page.
- **Highlight on select** (`instant`). A selection is saved as a quote at once, in the first colour the reader has not hidden, and marked on the page. Off by default.

## Amendment: KOReader sync (12 December 2026)

Plan-Listen's D-K left KOReader sync "on request"; the owner asked for everything that was not built. It is the protocol of KOReader's own `kosync.koplugin`, read from its source: `GET /users/auth`, `PUT /syncs/progress`, `GET /syncs/progress/{document}`, the account as `x-auth-user` and `x-auth-key` (the MD5 of the password), and a book named by the partial MD5 of its file (samples of 1 KiB at 0, 1 KiB, 4 KiB … 1 GiB, stopping at the end of the file). `lib/reader/kosync.dart` holds the client and the file name; the account is in the phone's secure storage, set on the reader's settings sheet (*Sync*), and Save asks the server whether it knows the user before it keeps anything.

- **Coming in.** When the book opens, and the Tippani server holds no newer place, the sync server's place is offered through the same bar as the Tippani server's (*Continue from KOReader at 60%?*) if another device wrote it, it is newer than this phone's own and it differs by half a percent or more. Continuing goes to the percentage, because KOReader's `progress` is an XPointer, which an EPUB CFI is not.
- **Going out.** A page turned by the reader sends the CFI as `progress` (a Tippani on another phone can use it) and the percentage. Nothing is sent until the server has been looked at, and not at all when it could not be reached, so an older place never overwrites a newer one.
- **Limits, said plainly.** KOReader navigates by `progress`, so a place sent from here moves another KOReader only by showing where this phone is; it does not jump there. The match is by file, so the same book as a different file is a different book. Not run against a real KOReader, Grimmory or `koreader-sync-server`: the tests answer as the protocol's source says they do.

**Amended 12 December 2026: the mark is a wavy underline.** The read-along sentence was an amber block, which the owner could not tell from a saved highlight. It is now a wavy red underline with no background, a mark no saved colour uses. The test reads the painted style of the range (underline, wavy, no fill).
