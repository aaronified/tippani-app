# ADR-0070: A face is framed on the phone before it is sent

- **Status:** Accepted. The owner's request, 7 December 2026: implement the server's photo editing option for the character and people images.

**Decided.** A person's portrait and a character's picture are shown as circles and stored as squares, as on the website (its ADR-0903). The app ports the frame editor for that one frame:

- **A new picture** chosen from the phone is opened in the editor when the circle would cut more than two per cent of it; a picture that already fits goes up as it was chosen. The framed file is a PNG up to 1000 px across, named `portrait.png` or `character.png`.
- **A kept picture** has a Reframe item in the menu. It reads the phone's own copy, and keeps nothing when the reader presses the tick without having moved it.
- **The editor:** drag to move, pinch or slide to zoom, "Fill" covers the circle, "Fit" shows the whole picture with the gap filled from the picture's own edge colours. The part the circle will cut is dimmed. The cross discards, the tick keeps.

**Why.** A wide photo chosen for a circle was centre-cropped by the server with no say from the reader, so a face off to one side was lost. Framing it where it is chosen puts the reader's choice in front of the cut.

**Instead of.** Sending the original and framing on the server (the server has no editor and keeps one copy); a crop-only tool (it cannot show the whole picture in a circle).

**Costs.**

- A picture chosen from a link goes by its address, so it is not framed first; Reframe is there once the server has kept it.
- The output is PNG, where the website writes JPEG, so a photographic portrait is a larger file.
