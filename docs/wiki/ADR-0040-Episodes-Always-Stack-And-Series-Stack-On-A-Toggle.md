# ADR-0040: Episodes always stack, and series stack on a toggle

- **Status:** Accepted. The owner, 29 November 2026: "Episodes should always stack. Series can be a toggle based." The mockup was approved the same day. **Only books stack, and the count words, are superseded by [ADR-0120](ADR-0120-A-Shows-Episodes-Stack-As-A-Books-Parts-Do-And-A-Pile-Reads-As-A-Works-Card.md):** a show's episodes stack too, and a book read in parts counts parts.

**Decided.** In a list or a wall of covers, books that belong to one show are gathered into one pile. Two or more books of one show, with an episode title among them ("Ep. 1: ...", "Episode 4", "Part 2"), always stack. Other books of one series stack only while the Stack series button beside Group is on; it is off by default and remembered. A show with one work is shown as that work. Only books stack: a film, a show or a game never goes in a pile.

**The show** is the work's series (what Audiobookshelf and the server call it) without its number, so "Mythos #3" belongs to "Mythos"; letter case is ignored. The number orders the works inside the pile; works with no number follow, by title.

**The pile** shows the first work's cover with two sheets behind it and a count ("4 books", "3 episodes"), the show's name and its makers. A tap opens a page of the usual tiles in series order, with how many are finished. Stacking happens inside each group (Group by decade can split a series across headings), and not while works are being selected for a bulk change, so the choice stays exact.

**Limits.** The series comes from a work's details, which Audiobookshelf's books get from the mirror's detail fetch; a book whose details have not been fetched yet has no series and stands on its own until they are. A long press on a pile does nothing; the works inside have it.
