# ADR-0101: The app has no reader of its own, and KOReader reads

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. Supersedes the reader's ADRs (0089, 0093, 0094, 0095, 0096, 0097, 0100).

**What was decided.** The built-in ebook reader is removed: the Dart (`lib/reader/`), the engine and its page (`assets/reader/`, foliate-js and PDF.js), its tests and the `webview_flutter` dependency. A book file on the phone opens in KOReader (ADR-0099) when KOReader reads its type and is installed, and in whatever else the phone offers when not.

1. **Why.** The reader was the largest thing in the app (about five thousand lines of Dart, a JavaScript engine, thirteen test files and a second language to test) and the one that kept failing on real phones: text selection that could not be cancelled, a grey wash over the whole screen on a long press that no code in the app draws, a menu that needed a redesign. KOReader is a reader already, on the owner's e-reader and phone, and the Tippani plugin already brings the shelf, the notes and the place across (ADR-0072, 0098, 0099).
2. **What goes with it.** In-app reading, highlight capture and the quote bar, bookmarks on the page, the reader's own fonts screen (and the three bundled faces only it used), speed reading, reading aloud of a book page, the in-app KOSync client and the reading place kept on the phone.
3. **What stays.** Everything that was not the reader's: the library, quotes made anywhere else, listening to audiobooks, reading aloud of a quote, KOReader setup, the shelf, Open in KOReader, and Import from KOReader. The partial-MD5 function KOReader names files by moved to `lib/koreader/partial_md5.dart`.
4. **Import from KOReader no longer moves a place.** It had stored the place in the reader's memory, which no longer exists; KOReader's own sync already tells the server where the book was left, so the app has nothing to keep. It still queues the highlights.

**Rejected.** Keeping the reader frozen "as is": it would still need every fix. Removing only its screen and keeping the engine: nothing would use it.

**The dictionary stays.** The Dictionaries and Saved words screens in Settings (ADR-0094) are kept, and the dictionary is reached from a quote instead (ADR-0102).

**Cost.** A phone with no KOReader cannot read a book from inside the app; it is offered KOReader's page instead.
