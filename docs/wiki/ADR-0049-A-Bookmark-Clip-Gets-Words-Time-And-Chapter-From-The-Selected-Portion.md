# ADR-0049: A bookmark clip gets its words, time and chapter from the selected portion

- **Status:** Accepted. The owner, 2 December 2026, answering the seven questions of the "Bookmark Words" mockup one at a time. Six answers matched the recommendation; the second did not (see below).

**Decided.**

1. **The chapter is where the selected portion starts.** When a portion crosses a chapter line, the quote is filed under the start chapter, and the end chapter is also saved and shown. The one-tap "Start at Chapter N" snaps the portion to the chapter's start.
2. **The Audiobookshelf bookmark always moves to the start of the portion.** There is no switch. *This was not the recommendation:* the mockup proposed a switch, off by default, so Tippani would not change Audiobookshelf data unasked. The owner chose to always move it. Costs are below.
3. **The default portion is the whole clip.** It shows a warning when it crosses a chapter. Guessing a smaller default would sometimes cut the quote.
4. **Words are put to the whole clip in the background, while charging.** The reader then picks the portion from the sentences. The owner later added: the online recogniser and the phone's own recogniser can run any time there is a connection (they are "not much problematic"), so the wait for charging is for Tippani's own model; the build confirms this against the battery cost it measures. This needs a model that gives sentence times; with the phone's own speech service the reader picks on the waveform and only that part is read.
5. **Tippani builds and ships its own speech model, English first.** The phone's speech service cannot be relied on for saved audio: Google's recogniser may answer `no_match` to a stream it is handed ([ADR-0045](ADR-0045-A-Bookmark-Without-Words-Says-What-To-Do-And-Can-Try-Online.md)). Size, speed, battery and accuracy are not measured, so a short trial on the owner's phone comes before the model is built into the app.
6. **No transcription on the server.** It would add processing load and I/O to the server. Everything runs on the phone.
7. **The server's quote gets numeric time fields** (start, end, chapter) so "Play from here" can jump to the exact moment. The server's quote schema has not been checked yet; that check comes first, and the server change gets its own ADR and pull request.

**Why.** A longer clip often straddles a chapter boundary, and a quote saved near a chapter's start or end must keep the right time and chapter ("this is important when i save something near the chapter's start or end"). Filing by the portion's start keeps the quote where it begins.

**Costs and risks.**

- **Item 2 changes the owner's Audiobookshelf data without asking each time.** A mistaken portion moves that bookmark. Not decided: showing the move on the card before saving, and keeping the old bookmark time so it can be put back. Both are proposed for the build and need the owner's word.
- **Item 5 is unmeasured.** Model sizes are estimates, and sentence times from the model are assumed, not tested. (Correction, 3 December: the trial found the model gives no times; they come from voice-activity detection, see [ADR-0051](ADR-0051-Tippanis-Own-Speech-Model-Is-Whisper-Through-Sherpa-Onnx-Tiny-First.md).) If the trial shows the model is too big or too slow, this decision comes back to the owner.
- **Item 7 is a change to both repositories,** and an older server will not have the fields, so "Play from here" needs a fallback for it.
