# ADR-0158: One template per kind of field, and a date is taken by one

- **Status:** Accepted and built (issue #453). Tested in widget tests; **not verified on a phone.**

The owner, 26 December 2026, after typing "c. kkk1881" into a person's Born:

> "The date fields need a redesign. They must remain inline, but, A) should only allow numbers and the different date dividers. B) have a
> calendar picker option (which must support BCE) C) a circa flag."

and, of every place a date is entered:

> "All date fields must be the same. Use a single template for all. So that changing them is easy. Refactor everything on this principle and
> follow this strictly in the future too (should mostly be aligned already)."

**Decided.** One template per kind of field or control; differences are parameters. For dates:

1. `lib/widgets/date_field.dart` is the only place a date or a year is taken. `InlineDate` is its form on a page (pencil, tick and cross, as
   `InlineText`), `DateBox` its form inside a form or a dialog. A work's date is inline like the rest, and the Year dialog is gone.
   A box with no name of its own (a birth has "Born") is named by its `DateSpec`: "Date" where a month or a day can be given, "Year" where
   only a year can (a catalogue search, a year set on many works). The work's box was "Year" over a hint asking for DD/MM/YYYY.
2. A `DateSpec` says how one differs: the coarsest and finest it takes, whether it may be before the common era, whether "about" can be kept,
   the range, and whether it must be past.

| Field | Finest | BCE | Circa | Years |
|---|---|---|---|---|
| Born, died (person, character) | day | yes | kept as "c. " in the value | 1 to 3000, BCE to 3000 |
| A quote's date | day | yes | yes | 1 to 3000, BCE to 3000 |
| A work's date, on its form and its page | day | yes | yes | 1 to 3000, BCE to 4000 |
| The year set on several works at once | year | yes | yes | 1 to 3000, BCE to 4000 |
| Started, finished | day | no | no | 1000 to 3000, not after tomorrow |
| Fill an anthology by the dates saved (From, To) | a whole day | no | no | 1000 to 3000, not after tomorrow |
| The year a catalogue is searched with | year | no | no | 1 to 3000 |

3. Only figures and `/ - .` can be typed, and a space after a figure is a divider, except after a word. A text with a
   word in it and two groups of figures ("10 November 1938" pasted) is not taken at all, so that it is not run into October 1938; typed key
   by key, the word takes the divider before it. When anything else typed or pasted is left out, the box
   says so in its error line ("Only figures and the dividers / - . can be typed here.") until the reader next types something it takes
   whole; "May 1897" pasted used to become 1897 with nothing said. The shapes: YYYY, MM/YYYY, DD/MM/YYYY (day first), YYYY-MM and YYYY-MM-DD. A date that never was is refused with
   a sentence and the field stays open.
4. The picker beside the box is wheels: Day, Month, Century, Decade and Year. "—" on Day or Month stops at a month or a year (a field that
   takes a whole date offers none), and a field that takes a year alone has the last three. Each wheel offers only what the field can hold.
   There is no year 0: with century and decade at 0 the Year wheel starts at 1, and a year turned to 0 becomes 1. The chosen date is written
   in words at the top, and one "Use" button takes it. February's length before the common era goes by the year's own number (4 BCE has a
   29 February, 5 BCE has none), as the server and the web count it, so that no date the app takes is refused at a sync.
5. A value is stored as `YYYY[-MM[-DD]]`, with "-" and four digits before the common era. A value the field cannot read ("Third Age 2968") is
   shown as kept and sent back unchanged until the reader types over it or removes it; one it can read is not rewritten by opening it.
6. At rest a date is said in words by `lib/text/human_date.dart`.

**Why.** Born and Died took any text, a quote's date checked its shape on Save, a work's year had a window of its own and reading dates used the
platform's calendar, which has no BCE and cannot stop at a month. Each change had to be made in each. Not taken: a shared helper under
separate fields, which leaves the next difference to be written twice; and Flutter's `showDatePicker` with a BCE switch beside it, which cannot
hold a year alone. A calendar grid with a level for days, months, years and centuries was built first and dropped: reaching another decade
or century took a walk up and down its levels, behind a title that did not look pressable. A strip of buttons for −100 to +100 years on that
grid was drawn and refused as not intuitive. The owner chose wheels from a mockup.

**Consequences.**

- `test/widgets/one_date_field_test.dart` reads `lib/` and fails on a platform date picker, a datetime keyboard, or a text field for a date or
  a year outside `date_field.dart`. A new difference is a `DateSpec` field, not a new widget.
- The same rule binds every other kind of control (below); `CLAUDE.md` carries it.
- The web app has its own component to build (issue #453).

## The other controls

| Kind | Template |
|---|---|
| A box for words or numbers; a box that narrows a list; one of a list | `AppTextField`, `AppSearchField`, `AppDropdown` (`lib/widgets/app_field.dart`) |
| A switch, a tick box, a radio row | `lib/widgets/toggles.dart` |
| A chip | `AppChip` (`lib/widgets/app_chip.dart`) |
| The tick and cross that end an edit | `EditKeys` (`lib/detail/inline_edit.dart`) |
| A line that says something failed | `ErrorLine`; with Details or Try again, `ProblemNote` (`lib/widgets/problem_note.dart`) |
| A yes-or-no question; one line asked for | `confirmDialog` (`lib/widgets/dialogs.dart`), `askText` (`lib/widgets/text_prompt.dart`) |
| An empty page; a page that could not be read | `EmptyState` (`lib/screens/library_widgets.dart`), `ProblemState` |

`test/widgets/one_template_test.dart` reads `lib/` and fails on any of these written by hand. Where a place is a different thing, the test
counts it and says why.

**Where two copies differed, one was kept:**

- Audiobookshelf's mirrored libraries are ticked at the start of the row, as on the two server pages; they were at the end.
- A dropdown's chevron stands at the end of its box; in some it followed the words.
- The words of an audiobook bookmark end with the tick then the cross, the tick lit only when they changed; it was cross then tick.
- A search box shows the search key on the keyboard and its magnifier at one size.
- A label of a box of several lines rests by its first line.
- An empty page shows a glyph in a circle over its words; some twenty showed a bare line.
- A page that could not be read shows the alert glyph over the sentence, and its button is filled; it was outlined.

**Left as they are**, being other controls: the home page's search of pills (`token_search.dart`), the search pill in a page's bar
(`BarSearch`), a dropdown that is typed into (an anthology picked to fill from), a dialog with several fields, a choice or a picture, a
sentence saying one section of a page has nothing, and a button that reads one row or section again.

## A work's month and day

The owner, 26 December 2026: *"A work may also have a date (e.g. a first publication date)."* and *"yes, fill day and month from lookups too."*

A work keeps `monthDay` ("", "MM" or "MM-DD") beside its year, as the server does (`published_md`, `release_md`, the server's ADR-0993), and
whether it is the reader's own (library schema 15). The Date field on the work's form and page (called Year until 1 January 2027) takes the whole date and says it in words;
lists, cards and headers go on showing the year. Setting a year on several works sets a year, and a changed year drops the month and day.

- **Lookups on the phone** fill them by the server's table: only where the supplier's year is the one kept, as far as the supplier states
  and never an invented 01, never over one already there and never where the reader set or cleared it. A check offers the whole date as
  "Month and day" and does not tick it over the reader's decision or a different year.
- **Sync.** They are part of what a work is compared by. A save leaves the key out, so the server keeps its own, unless the phone's is the
  reader's change or fills a server that has none. One the server marks as cleared by the reader is taken out on the phone. Two that differ
  are a conflict, shown as one Year row in words.
- **An older server** has no such keys. The phone keeps its own, sends nothing of them, reports no difference, and sends them once the server
  answers with the key. Until then a work holding one is read again at each sync.
- **The reader's mark** is not copied from the server: the app reads it only when it is about to send that work, so a lookup on the phone may
  fill one the reader cleared on the web until the next sync takes it out again.
- **Markdown** writes `month_day: 11-10` and reads it back; a backup keeps both fields.
