# Plan: the reader, what it lacks

Source of truth: this page. **Proposed, not scheduled.** The owner orders the queue; this page is an input to it, not a place in it.

## What the reader has now

Built in [ADR-0089](ADR-0089-The-App-Has-Its-Own-Ebook-Reader-And-A-Highlight-Is-A-Quote.md) (code in `lib/reader/`, engine in `assets/reader/`):

- A downloaded book opens in the app, drawn by foliate-js (the Readest fork, MIT) in a WebView, served from the loopback. EPUB is the format tested end to end; MOBI, AZW3, FB2, CBZ and PDF open through the same screen and have not been tried on a phone.
- Contents, in-book search, and page settings (theme, text size, line spacing, margins, font, pages or scroll, justify, hyphenation, animation) kept for all books.
- A highlight with a colour and an optional note is a quote of the work, synced like any quote.
- Where the reader was is kept on the phone, per book and format.

## What is compared, and what could not be

The comparison is with Readest, from its README. Kobo could not be compared from primary sources: help.kobo.com was blocked from the session that wrote this, so nothing here says what Kobo does. "Kobalt" was not identified, so it is not compared either.

## The ranked gaps

Criterion: value to a self-hosted quotes and highlights app, divided by build cost. The ranks are a judgement, not a measurement.

| Rank | Gap | Note |
|---|---|---|
| 1 | Progress sync to the Tippani server | The place in a book follows the reader between phone and server. |
| 2 | Bookmarks as their own mark | A page marker that is not a highlight and not a quote. |
| 3 | Dictionary and Wikipedia look-up | On a selection. |
| 4 | Keep the screen awake | While reading. |
| 5 | Translate a selection | Routed through the server's translate engine, as a quote's translation already is ([ADR-0068](ADR-0068-Translate-Is-A-Press-On-The-Quote-And-The-Server-Does-The-Work.md)). |
| 6 | KOReader sync of progress, notes and bookmarks | Reuses the progress endpoint of gap 1; the plugin is in [tippani.koreader](https://github.com/aaronified/tippani.koreader). |
| 7 | Bundled ebook fonts, and custom fonts uploaded and synced with the server | Libron, Atkinson Hyperlegible and Literata are the candidates; in progress. |
| 8 | Read aloud | |

After those, unranked: a reading ruler, paragraph mode, speed reading, read-along with an audiobook, and an instant annotation mode.
