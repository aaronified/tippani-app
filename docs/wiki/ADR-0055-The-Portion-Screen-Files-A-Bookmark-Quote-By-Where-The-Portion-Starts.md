# ADR-0055: The portion screen files a bookmark quote by where the portion starts

- **Status:** Accepted; its sending to Pending imports is superseded by [ADR-0113](ADR-0113-A-Bookmark-Is-Added-To-The-Annotations-On-The-Phone-And-Tuned-Again-From-Its-Quote.md). Builds the first slice of [ADR-0049](ADR-0049-A-Bookmark-Clip-Gets-Words-Time-And-Chapter-From-The-Selected-Portion.md), whose seven answers the owner gave on the "Bookmark Words" mockup. The wiki check will report gaps at ADR-0053 and ADR-0054 until the two open pull requests that hold them are merged; this page is numbered after them on purpose.

**What was built.**

1. **The clip knows where it lies.** The native row now keeps `clipStart` (seconds in the whole book) and `clipSeconds`, the sentences of the whole clip with their start and end (seconds from the clip's start; empty when the engine gives no times), and the chosen `portionStart` and `portionEnd`. The transcription runner asks the engine for the timed answer (`transcribeTimed`), so Tippani's own model's sentences are kept. A row made before this change has none of these and keeps the old way: filed under the press, queued on its own.
2. **The portion screen** (`lib/screens/listen/bookmark_portion_screen.dart`), opened from a card in Bookmarks. The whole clip is selected when it opens (answer 3). A range slider with two handles, a dashed line at each chapter start and a mark where the reader pressed; Starts and Ends with plus and minus one second; a "Filed under" card; when the portion crosses a chapter line the card turns to a warning, says how far before the next chapter the start is, and offers **Start at Chapter N** (one tap). With sentences, the list shows the chapter lines between sentences, one tap sets the start, a second tap sets the end, and the handles follow; the quote's words are then only the selected sentences. Without sentence times the whole clip's words are sent and the screen says so.
3. **Filing** (`lib/listen/portion/portion.dart`, pure): the chapter is the one that holds the portion's start; the end chapter is kept when it is another one. A portion that stops on a chapter line has not reached it. The snap goes to the line of the chapter the portion ends in.
4. **Sending** (`BookmarkPipeline.sendPortion`): the file in Pending imports has the portion as its location (`1:08:20–1:09:05 · Chapter`), the start chapter as its heading and, when it crosses, "ends in Chapter M". Then the Audiobookshelf bookmark always moves to the portion's start (answer 2): the new bookmark is made first, titled with the first words, and the old one at the press is deleted after, so a failure leaves two bookmarks and never none. The quote never waits on the move; the screen closes at once and a message says what happened ([ADR-0041](ADR-0041-List-Actions-Never-Lock-The-Screen.md)). The native title step is told when the bookmark moved so it does not send a title to the press time.
5. **The audio fields** (`lib/listen/portion/quote_audio.dart`): `QuoteAudio` writes and reads the server's `audio` object exactly as the server's contract has it (`start` required, `end`, `item_id`, `chapter` and `end_chapter` as zero-based index and title, `end_chapter` only when different, `{"clear": true}` to remove), and `QuoteAudio.withAudio` adds it to a body only when the server has the capability `quote-audio-time`. On an older server nothing changes: the text chapter and location above are all there is.

**What remains, and why.**

- **Done in [ADR-0057](ADR-0057-A-Bookmark-Quote-Keeps-Its-Audio-Time-On-The-Phone-And-Plays-From-Here.md):** the audio fields are stored on the phone's quote, sent to a server that has `quote-audio-time`, read back on sync and handed over from Pending imports; **Play from here** is on the quote page. ADR-0057 also lists what still remains of this page's list (waveform, engine line, Imports banner polish, words for just the portion).
- **Words for just the portion with the phone's own service.** With no sentence times the words are those of the whole clip, with a note. Reading only the chosen range again needs a native call that decodes a range of the clip (`PcmDecoder` can) and a button, "Put words to this portion".
- **Waveform** and **Play portion** (the clip's audio on the screen). The track is a plain range slider with chapter lines; there is no wave and no player for the clip yet.
- **Engine name on the screen**, the Imports tab's waiting cards from the mockup, the filter chips and the "No way to put words to clips yet" banner on Bookmarks.
- **A press still waiting to be sent to Audiobookshelf is not moved** (`BookmarkMove.notSent`); the queue sends it where it was pressed. A retry of a failed move is not kept either. (Both are done in ADR-0057: the move is queued and retried.)
- Background transcription of the whole clip while charging, and the phone's routes at any time (answer 4), are as ADR-0052 left them; this change does not alter the gates.

**Deviations from the mockup.**

- No waveform bars (see above); the range slider and chapter lines carry the same information.
- Bookmarks cards open the portion screen on a tap; a transcribed clip is no longer queued by opening Pending imports. Its owner chooses the portion and sends it. Rows without clip bounds are still queued automatically.
- The Bengali words for the new screen are not reviewed.
- The "Filed under" card and the warning are one card, as in the mockup's first screen, and stay one card when there are sentences.

**Not tested.** Nothing was run on a phone. The Kotlin changes are covered by JVM tests (the row's new fields survive a restart, an old row reads back with no bounds, the runner keeps timed sentences); `ClipFinisher`'s clip start is worked out from the press and the captured lead-in, or from the file window, and is not covered by a test because it needs a device.

## Amendment: following the handles, listening and correcting (11 December 2026)

The screen keeps its controls fixed at the top and scrolls only the sentences, so the words stay in view while a handle is dragged; moving a handle, or pressing its one-second buttons, scrolls the sentence at that time into view. The clip can be heard (`playClip`, the portion or one sentence; the book is paused first), and a sentence is corrected where it stands (`setTranscript`: the new text of each sentence, the engine's times unchanged), because the engine mishears and the reader is the judge. The player's bookmark mark is lit across the whole bookmark (the chosen portion, else the clip, else the second pressed), on the same rule in Dart and in the engine.

## Amendment: short screens, and a clip with no words (24 December 2026)

**The controls stay put only where there is room.** Under about 600 logical pixels of height at normal text (more as the text grows), which is a small phone, large text or the keyboard up, the screen is one scroll: controls, then words, with Add pinned below. There the words no longer follow a handle, because that would scroll the handle from under the finger. Rejected: a smaller share of the height for the controls, which cuts them and still leaves the words a line or two.

**A clip with no words says so.** It offers **Type them yourself** where the words would be, and says when the clip is still being recorded. Add to annotations is off until there are words. On the one-scroll screen the words' place is below the fold, so "No words yet" stands above Add instead; it goes back to the words' place while they are typed, because the keyboard leaves no room. A row the reader typed words into reads as ready, though the native row has not moved on.

## Amendment: every row opens, and typed or cleared words (24 December 2026)

This changes item 3 of [ADR-0113](ADR-0113-A-Bookmark-Is-Added-To-The-Annotations-On-The-Phone-And-Tuned-Again-From-Its-Quote.md), where only a ready row opened from a work's page.

**Every row opens, from the Bookmarks tab and from a work's page.** The amendment above offers **Type them yourself** on the screen, but the two lists did not open a row with no words, so it could not be reached. A row still being recorded, or with no clip to make, has no times and opens as a row made before the portion screen does, where typed words can be corrected too. Its card in Bookmarks has a **Type them yourself** button where **Choose words** would be. Rejected: opening only rows with clip times, which leaves out the failed and the recording ones.

**Words the reader typed are not written over.** A run that is still hearing the clip writes neither its words nor its sentences nor a failure onto a row that has words by then. A text typed for the whole clip drops any sentences, which are not what the reader has. On the screen, a box being typed in stays when the phone's words arrive, and a box left as it opened writes nothing.

**Clearing every word means none, not an empty text.** An empty text counted as words, so the phone never made them again. The row is kept with no words and no sentences and goes back to waiting (`clipped`, or `pending` with no clip); rows saved empty by an earlier release are read the same way. A row already added stays `queued`, so it cannot be added twice, and the phone puts words to it again. The Audiobookshelf title already sent is left as it is and is not sent again, as with any correction. Rejected: refusing to clear (the reader's tick would be undone without a word), and sending the new words to Audiobookshelf as a second title.

