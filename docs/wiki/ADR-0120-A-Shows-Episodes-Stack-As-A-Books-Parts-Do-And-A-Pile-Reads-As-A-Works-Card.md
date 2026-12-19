# ADR-0120: A show's episodes stack as a book's parts do, and a pile reads as a work's card

- **Status:** Accepted and built. Supersedes the last sentence of [ADR-0040](ADR-0040-Episodes-Always-Stack-And-Series-Stack-On-A-Toggle.md)'s
  decision, *"Only books stack: a film, a show or a game never goes in a pile"*, and its count words; the rest of ADR-0040 stands. The owner,
  December 2026, on review finding F-031 (issue #264): a show's episodes must stack like a book's parts do. The review had a 200-episode show
  drawn as 200 cards in the Catalogue ("207 works") beside a serialised book drawn as one pile, and the pile without the chevron, the kind and
  the quotes chip every other card wears, and counting a book's parts as "episodes".

## Decision

- **A show's works in one series always stack.** A show's works that share a series are its episodes, whatever their titles say, so two or
  more of them are one pile in the Catalogue, with no switch to turn on. "The Endless Show #1" to "#200" are one card.
- **Books keep ADR-0040's rule.** Books of one series always stack when one of them has an episode title ("Part 2", "Ep. 3: ..."), and other
  books of one series stack only while Stack series is on.
- **Films and games never stack.** A film series ("Alien #1", "Alien #2") is a run of whole works, each a card of its own. Only books and shows
  are piled, because only they come in parts and episodes; nothing else in the code reads a series as episodes.
- **A book and a show of one name are two piles.** The pile is the kind and the series name together, so a novel read in parts and the show
  made from it do not fall into one.
- **The count says what is inside.** A show's pile counts **episodes** ("200 episodes"), a book read in parts counts **parts** ("3 parts",
  Bengali `3টা খণ্ড`), and a series of whole books, stacked by the switch, counts **books** ("4 books").
- **A pile reads as a work's card.** In the list it wears what a work's row wears (`WorkTile`): the pile of covers, the name, the makers, the
  count and how many are finished, the quotes chip (the quotes of all its works, in the same words as a work's: "Quotes only · 7" for a show,
  "12 quotes" or "No quotes yet" for a book, and a Video chip when any of its episodes has its video on a source), the kind ("SHOW", "BOOK")
  and the chevron that says a tap opens it.
- **A pile stands under the name it prints.** In title order it is placed by its show's name, and the A-Z strip files it there: "The Endless
  Show" is with the T's, not with "Episode 1" among the E's. In every other order it stands where its first work stood, as before.

## What stays

The count over the list ("207 works") still counts works, not cards, as it does for a book's pile. Stacking still happens inside each group,
and not while works are picked for a bulk change or a search is marking them. A pile opens on the page of its works in series order.

## Limits

A show is piled by its series, which the server or the reader sets; episodes with no series stand on their own. A season of a show kept as one
work with its episodes inside it (quotes with a season and episode) is one work, not a pile, and is untouched.
