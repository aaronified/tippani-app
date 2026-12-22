# ADR-0125: A share picture prints about 1,200 letters of a passage and says it continues

- **Status:** Accepted and built. Review finding F-028 (issue #261: "the share preview for a 10,000-character quote is endless"). The
  preview's fold (Show more) came first; whether the saved picture itself should be cut was left to the owner, who delegated it.

## Decision

1. **Each passage on the picture is bounded:** the quote, its translation and its note each print at most 1,200 letters and at most 30
   lines (`lib/share/picture_cut.dart`). 1,200 letters of the quote's own type fill about a card; past that the picture becomes a strip
   that every messaging app shrinks until it cannot be read. The line bound is there so a poem of short lines is bounded as a page of
   prose is.
2. **The cut is honest.** It falls at the last space before the bound (or between letters where a passage has no spaces near it, never
   inside a Bengali conjunct: letters are counted as a reader sees them), ends in "…", and a small line under the passage says
   "Continues beyond this picture", in the same type as the picture's other small lines.
3. **Only the picture is cut.** The plain text shared with the picture, Copy, Save as a file and every words format carry the whole
   passage. A reader who wants all of it sends words, which the share screen already suggests for a tall picture.

## Rejected

- **No bound** (the picture as long as the quote): a 10,000-letter quote made a 1280 × 60,000 pixel file that no app shows legibly.
- **Shrinking the type to fit**: a strip of tiny type is the failure being fixed.
- **Splitting into several pictures**: a share sheet takes one picture from this screen, and a set of cards is a feature, not a fix.

## Costs

A long quote's picture no longer holds every word; a reader who shares only the picture sends part of it, said so on the picture itself.
