# ADR-0126: A long unbroken word breaks at its separators, on screen only

- **Status:** Accepted and built. Review finding F-013 (issue #246: "#tag-/number-3", usernames and domain names broken mid-word). Words
  with spaces, buttons and segments were fixed first; one-word tokens were left to the owner, who delegated the choice.

## Decision

1. **A long tag, a username, an address or a link's name is drawn with places to break at its natural separators**: after `/ . - _`
   and before `@ #`, as a person would split `reading.list_for_winter@home` across two lines. Between two digits no place is offered, so
   `3.14` and `1.200` stay whole. Only where no such place fits a line does Flutter fall back to breaking between letters, the last
   resort.
2. **It is drawn, never stored.** `softBreaks` (`lib/text/soft_breaks.dart`) offers each place with a zero-width space in the string
   handed to the painter, and `BreakableText` is a `Text` of the word as given, so a screen reader reads the word and nothing that is
   copied, shared, saved, searched or compared ever carries the extra character. None of the sites is selectable text, which would copy
   what is drawn; a selectable address (the KOReader setup, Readest's values) keeps plain text for that reason.
3. **Where it is used:** a tag's name on the Tags screen, its dialogs and the tag picker, tag chips on the library and its cards, the tag
   line on a words card, the username on Account and in the admin's list of users, the Audiobookshelf address on Libraries, a link's
   chip on a work page, and a tag's row under Top tags on Statistics. A single long word with no separator still breaks between letters.

## Rejected

- **Ellipsis**: a shortened tag and a short tag look alike, and the name is what the row is for.
- **Soft hyphens**: they draw a hyphen that is not part of a username or a domain, which reads as a different word.
- **Zero-width spaces in stored text**: they would travel into exports, the server and the clipboard, and make two equal tags unequal.

## Costs

A new site that draws a one-word token must choose `BreakableText`; a plain `Text` there still breaks between letters.
