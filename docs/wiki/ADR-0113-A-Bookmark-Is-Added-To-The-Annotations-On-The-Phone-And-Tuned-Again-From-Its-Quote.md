# ADR-0113: A bookmark is added to the annotations on the phone, and tuned again from its quote

- **Status:** Accepted. The owner approved the mockup. Supersedes item 6 of [ADR-0057](ADR-0057-A-Bookmark-Quote-Keeps-Its-Audio-Time-On-The-Phone-And-Plays-From-Here.md) (the phone keeping the audio time of a quote waiting in Pending imports) and the sending step of [ADR-0055](ADR-0055-The-Portion-Screen-Files-A-Bookmark-Quote-By-Where-The-Portion-Starts.md) and [ADR-0035](ADR-0035-A-Waiting-Quotes-Words-Are-Edited-On-Its-Own-Door-And-A-Bookmark-Is-Queued-As-One-File.md) (one Markdown file per bookmark). The words, the portion and the Audiobookshelf move are unchanged.

## Decision

1. **The tuning screen ends in Add to annotations.** `BookmarkPipeline.addPortion` finds the work of the clip's book through its audiobook edition and writes one quote to the phone's own library: the chosen words, the chapter where the portion starts, a location, the note "From an audiobook bookmark", the tag `bookmark`, and `audio` (start, end, item, chapters). The ordinary push sync sends it, with its audio, as it sends any quote ([ADR-0057](ADR-0057-A-Bookmark-Quote-Keeps-Its-Audio-Time-On-The-Phone-And-Plays-From-Here.md) items 4 and 5). The server changes nothing. The Audiobookshelf bookmark moves to the portion's start exactly as before, and the screen closes onto the work page, where the quote is one of the ordinary ones.
2. **A clip that cannot be tuned is added whole**, from the same screen, filed at the second it was pressed (`addWhole`).
3. **The work page lists the clips not yet added** inside the card it already has for pending imports: time, chapter, first words or "Waiting for words", a Pending or Ready chip, two rows and "N more". It is there only when the work has a clip to add. Opening the page also asks the phone to put words to waiting clips. A ready row opens the tuning screen. The old waiting row on Checks and Pending imports, and the link to Pending imports on the Bookmarks screen, are gone.
4. **Tune again.** A quote whose audio item and start lie inside a clip still on the phone gets **Tune** in its menu. It opens the same screen as a sheet, in edit mode, starting where the quote is, with **Save changes**, which calls `updateQuote` with the new words, chapter, location and audio and leaves the note, colour and tags alone. The link between clip and quote is the clip's whole span, so nothing new is stored and moving the portion does not break it. Once the phone no longer has the clip (it was deleted), there is no Tune.
5. **The work page's pending-imports card counts this work's imports only** (the staged files that would join it), for books, films and everything else, and is absent when there are none. Its button opens Pending imports as before; the queue itself is not filtered.
6. `QuoteAudioWaiting` stays: it is still read and drained by the sync, so a bookmark sent before this release keeps its time when it is approved. Nothing writes to it any more, and the footer "Already in Pending imports" stays for those clips.

## Rejected

- *Keeping the send to Pending imports and fixing its display.* The quote waited in a second queue, never showed on the work page, and could not be added to annotations; the time had to be kept on the phone beside the queue.
- *A separate Bookmarks section beside Quotes on the work page.* The owner wanted the page's design unchanged, so the clips join the card for waiting imports and a finished one becomes an ordinary quote.
- *Storing the link between clip and quote.* The audio item and start already say it.

## Cost

- **There is no second review in the server's queue.** The tuning screen is the review; a wrong quote is fixed with Tune or deleted like any quote.
- A clip the reader has deleted from the phone can no longer be tuned.
- Re-tuning replaces the quote's words with the clip's words for the portion, so hand edits to the quote's text are lost on Save changes.
- A book that is not in the library (no audiobook edition) cannot be added; the screen says so.
- The queue is not filtered to one work yet.

## Tests

`test/listen/bookmark_audio_test.dart` (the quote, whole, update, finding it again), `test/screens/bookmark_portion_test.dart` (the button, no work, tune mode), `test/screens/work_bookmarks_test.dart` (the rows, the press through to a quote on the page, Tune from the menu, the pending-imports button).

## Amendment: a bookmark titled on Audiobookshelf has not been added (24 December 2026)

The native row's states were planned in the order transcribed, queued, titled ([Plan-Listen](Plan-Listen.md)), and the screens read `titled` as added. The phone sends the Audiobookshelf title as soon as the words are made, before anything is added, and only a `transcribed` row becomes `titled`. So every synced bookmark lost **Add to annotations**, its pencil and its place on the work page (#402).

**Only `queued` means added.** Dart reads `titled` as `transcribed`, which also puts right the rows already stored as `titled`; no step leaves `queued`, so an added clip cannot be added again. The Bookmarks card no longer has a line of its own for a titled row. *Rejected: having the native side stop writing `titled` and rewrite stored rows. It changes what is on every phone to say what `titleSent` already says.*

**Cost.** A row whose quote was written but never marked `queued` (the app killed between the two, or, before this ADR, an upload whose answer was lost) offers Add again once titled, as it already did before its title was sent.
