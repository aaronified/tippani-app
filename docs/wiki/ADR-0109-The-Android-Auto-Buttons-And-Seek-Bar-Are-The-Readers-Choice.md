# ADR-0109: The Android Auto buttons and seek bar are the reader's choice

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a head unit** (Android Auto is not available on the build machine; the Kotlin unit tests and the app's tests pass, nothing has run in a car). The owner, 16 December 2026: "add an option to swap / choose the android auto buttons and seekbar."

**Buttons.** Android Auto's small player has two slots for the player's own buttons (see [ADR-0080](ADR-0080-Android-Autos-Small-Player-Gets-Rewind-And-Bookmark-And-A-Poster-And-The-Speed-And-Jump-Icons-Are-Redrawn.md)); the other buttons go to its overflow. Settings > Audiobookshelf > Listening > **Android Auto** has **Left button** and **Right button**, each one of Jump back, Jump forward, Speed or Bookmark. The two slots always hold different buttons: choosing the button the other side has swaps them. The default is what it was: Jump back on the left, Bookmark on the right. The phone's notification is not affected.

**Seek bar.** **Seek bar** is **This chapter** (the default: the bar is the chapter's own length, and next and previous chapter work) or **Whole book**. In the whole-book choice the car sees one item as long as the book, titled with the chapter being played, and seeking moves within the book; the next and previous chapter buttons are not offered there, because there is no next item to go to.

**Rejected.** A third layout with chapter skips in the whole-book bar: they would have to be custom buttons, which compete for the same two slots. Changing the phone's notification: the owner's request was for the car.

**Not done.** Nothing here has been seen in a car.
