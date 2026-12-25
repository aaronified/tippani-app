# ADR-0150: A dropped setting or anthology change is listed on Home, and the picture adjuster's answers stay at its foot

- **Status:** Accepted and built (issues #418, #422, #429 and #431). **Not verified on a phone.** Carries
  [ADR-0146](ADR-0146-A-Refused-Offline-Change-Is-Listed-On-Home-And-A-Continue-Listening-Title-Is-Said-Whole.md) to settings and
  anthologies, and [ADR-0147](ADR-0147-At-Large-Text-A-Row-Takes-A-Second-Line-And-A-Sheets-Save-Stays.md) to three more places.

## Decision

1. **A setting changed offline that does not reach the server is listed on Home** with the other refused changes, both when the
   server will not take it and when the setting had been changed somewhere else since. The phone then shows the server's value.
2. **A refused anthology change is listed there too**, with the anthology's name where the phone still knows it. The Anthologies
   page keeps its own note, which lasts until the app closes.
3. **On a phone too short for its top at this text size, the picture adjuster's Use this and Use as is stay at its foot.** The tilt
   controls scroll above them and give their room to the picture.
4. **A finished read's row takes a second line** where its dates, how it ended and the bin do not fit on one, at any text size.
5. **In Where this is, a chapter and page too long for the top bar stand under it** at normal text too.

## Why not

- **A note on the Settings pages.** The change may have been made days before, on a page the reader does not open again.
- **Laying the message over the adjuster's controls.** A message lies over no row and no button
  ([ADR-0141](ADR-0141-A-Message-Stands-Above-The-Mini-Player-The-Page-Ends-Above-It-And-One-With-A-Button-Goes-In-Time.md)).
- **The page number held and the chapter cut.** Two chapters that begin alike would read the same.

## Consequences

Dismissing the list on Home leaves the Anthologies page's note. On a short phone at large text with a message standing, the
adjuster's picture is still small, and the turn slider may be the only tilt control in view.
