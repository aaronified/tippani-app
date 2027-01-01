# ADR-0069: The share screen shows the picture first and pins its actions

- **Status:** Accepted. The owner's request, 6 December 2026: revamp the share screen; mockup approved 7 December ("build the share overhaul too as per the mockup").

**Decided.** The share screen is a frame with four parts, top to bottom: the title with what is being shared, one row of formats (it scrolls sideways under an edge fade when it is longer than the screen), the body, and Share, Copy and Save pinned under the body. A scroll cannot take the actions away.

- **Picture:** on a phone the picture on its tinted stage comes first, then one card of options (Look, Material, Faces, the Include parts, and the four toggles). From 720 dp wide the picture stands on the left and the options scroll on the right. Material opens the app's own list, anchored at its button, not the system menu.
- **Words:** Plain, Markdown, WhatsApp and Reddit swap the stage for the text box, with the Include parts above it, as before.
- **Book:** an anthology's EPUB shows its file row; Share and Save are the same pinned pair.
- **Buttons:** Copy is a labelled button; Save is a glyph with the tooltip "Save picture" (or "Save"). Copy for the picture says Copy and keeps "Copy picture" as its tooltip.

**Changed after the screenshot review in issue #327.** The screen wears the app's own parts rather than the mockup's. The formats and
parts are the app's chips; Share, Copy and Save float in one of the app's bars, as the tabs and the mini player do
([ADR-0130](ADR-0130-The-Mini-Player-Wears-The-Tab-Bars-Surface-And-The-Player-Holds-Still.md)), and the body fades above it where it has
more; Quote colour is a switch with a line saying what it adds, so whether it is on can be read. The face toggles stay chips.

**Why.** The old screen put format, look and material above the picture and the buttons below it, so on a phone the reader scrolled past the controls to see what they were making, then scrolled again to send it. What is used most (the picture, and sending it) is now in front.

**Instead of.** Tabs for picture and words (a second level of navigation for five formats that fit one row); keeping the buttons at the end of the scroll.

**Costs.**

- The "Format" and "Include" label above the chips for the words formats is gone from the format row; the chips speak for themselves.
- The size line says how wide the PNG is, not its height or weight; those are only known once the picture is made.
- Several quotes sharing keep their present Include chips and the Markdown import note; they are laid out in the new frame but were not redrawn.
