# ADR-0095: The reader offers to continue where another device left off

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. From the owner's reader comparison (Readest and Kobalt both keep a reading place across devices). The server half is Tippani ADR-0970 (`GET` and `PUT /reading-progress/{work_id}`, feature `reading-progress`). **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**

**What was decided.**

1. **The place is kept per work and format.** A page the reader turns is saved on the phone as before and, 600 ms later, sent to the server with the phone's name and the time. The server keeps the newest stamp.
2. **Opening a book asks the server first.** When the server holds a place that differs from the phone's and is later than the one the phone kept, a card at the top says "Continue from Tablet at 70%?" with **Continue** and **Stay here**. Nothing moves until the reader chooses; Kobalt's automatic jump is off by default there too, and is not built here.
3. **Two guards against overwriting.** Opening a book on its own saved place sends nothing, and nothing is sent before the server's place has been looked at, because a phone that merely opened a book would otherwise replace the place of the one that read it. While an offer waits, nothing is sent either.
4. **No connection, no server support, no place held:** nothing is offered and nothing is lost; the phone's own place works as before.

**Rejected.** Jumping to the newer place on open: it moves the reader without asking, which the owner's Kobalt notes treat as the option, not the default. Last write wins with no stamp: a phone opened after a long gap would win over the place just read.

**Not verified.** Only the controller and a stand-in server: no real second device, and no phone clock skew beyond the server's own five-minute clamp.
