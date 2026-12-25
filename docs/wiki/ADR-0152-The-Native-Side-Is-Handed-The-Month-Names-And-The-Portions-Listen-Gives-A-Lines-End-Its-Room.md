# ADR-0152: The native side is handed the month names, and the portion's Listen gives a line's end its room

- **Status:** Accepted and built (issues #436, #439 and #441). **Not verified on a phone.** Changes item 3 of
  [ADR-0151](ADR-0151-The-Catalogues-Titles-Are-Whole-At-Any-Text-Size-And-A-Clip-Is-Said-To-Be-In-Pending-Import-Only-Where-It-Was-Sent-There.md).

## Decision

1. **The app hands the native player the twelve month names** of its language with the other player settings, and again when the
   language changes. A bookmark pressed from the notification, a widget or a car is dated with them; before the app has said, the
   month is English.
2. **The portion's Listen button gives an end that is a line's own time the room that line's button gives** (0.35 s before, 0.3 s
   after). An end set by hand is played where it was put. Neither changes what the portion holds or where it is filed.

## Why not

- **The phone's own month names.** The app's language can differ from the phone's.
- **Room at both ends of every portion.** An end the reader set with the handles is the thing Listen is there to check.

## Consequences

A language chosen in the app reaches a press from a widget once the app has been opened in that language.
