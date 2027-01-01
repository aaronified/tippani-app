# ADR-0136: A settings row is one short line, with the same room round it, on a card

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #335.

**What was decided.**

1. **The Settings tab has the floating bar** of every other page ([ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md)).
2. **Settings are rows on cards**, App colours and Server administration included, under the headings of
   [ADR-0134](ADR-0134-A-Download-Says-How-It-Stands-In-Words-Apart-From-What-Deletes-It-And-The-Listening-Lists-Are-Cards.md).
3. **Every row keeps 16 above and below its words** (`CardRows`), however many lines it runs to.
4. **A row explains itself in one short line**, with no full stop. It keeps what the reader needs in order to decide, such as what is
   downloaded. A count in a badge is not repeated in the line, and a page that only admins reach does not say "Admins only".

**Why.** A list tile left to itself crowds a row of two or three lines against its card and floats a row of one, and long explanations
made most rows three lines.

**Consequences.** Rows of two lines or more are a little taller than before. A new row on a settings card gets its padding from the card,
and its line should fit a 412 wide phone at normal text.
