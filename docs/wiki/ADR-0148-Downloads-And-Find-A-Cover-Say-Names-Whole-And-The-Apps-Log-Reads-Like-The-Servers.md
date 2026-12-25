# ADR-0148: Downloads and Find a cover say names whole, and the app's log reads like the server's

- **Status:** Accepted and built (issues #394 and #396).

**Decided.**

1. **A download's title and credit, and a book file's title, take the lines they need, at every text size.** The reader picks what to
   play or open by them. ADR-0142 lets a shelf card end in "…" at normal size; these rows are a short list, as Continue listening is
   (ADR-0146).
2. **The source under a cover on Find a cover takes the lines it needs.** Every picture gives its source the height of the longest one,
   so the pictures stay one size.
3. **The app's log on screen is written as the server's is** (ADR-0139): each day once, above its lines, and a clock time on each line.
   The log as kept, copied and shared has the full date and time on every line, which still reads alone when pasted.

**Why not.**

- **Changing what the app keeps.** A line pasted out of a shared log would lose its day.
