# ADR-0100: The reader's bar has five actions with Listen in the middle, and the Reading sheet has three tabs

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. Looked at only in tests; no device. **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**

**What was decided.**

1. **The bar.** Above the actions it shows the chapter's name and the percentage read, over the scrubber. Below it are five actions with their whole labels: **Contents**, **Search**, **Listen** (in the middle, filled, because it is the one that changes what the screen is doing), **Notes** with its count, and **Reading**. The bar floats on the theme's own surface, not the page's colour, with Listen as a pill. The old bar had six equal tabs and three labels were cut ("Read alo…", "Speed re…", "Reading …").
2. **Listen** starts the voice and becomes **Stop reading** while it speaks, as before. **Speed reading** left the bar: it is a way of reading, so it lives under Modes.
3. **The Reading sheet** is titled Reading with a close button over three tabs in one rounded track. **Look** opens with a live preview of the page (colour, face, size, spacing, justification, boldness); the tabs are: **Look** (saved looks, page colour, font, size, line spacing, margins, Bold / Justify / Hyphenate as three full-width toggles, text weight), **Modes** (Focus: paragraph mode, reading ruler, speed reading; Selecting: highlight on select; Page: scrolling, animation, keep the screen on) and **Controls** (tap zones, each drawn as a small phone with its parts named Back, Menu and Next; KOReader sync). It was one scroll of six sections.
4. Nothing was removed and every setting keeps its place in the stored style, so a look saved before is a look now.

**Rejected.** Minutes left in the bar: the app has no measured reading speed for the reader, and a guess printed as a figure reads as a fact. A player row (previous, next, speed, sleep timer) in the bar: the voice speaks a page at a time and has no sentence to step to, so those buttons would have nothing to press. Both are plans, not decisions.
