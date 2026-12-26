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
   `InlineText`), `DateBox` its form inside a form or a dialog. A work's Year is inline like the rest, and the Year dialog is gone.
2. A `DateSpec` says how one differs: the coarsest and finest it takes, whether it may be before the common era, whether "about" can be kept,
   the range, and whether it must be past.

| Field | Finest | BCE | Circa | Years |
|---|---|---|---|---|
| Born, died (person, character) | day | yes | kept as "c. " in the value | 1 to 9999 |
| A quote's date | day | yes | yes | 1 to 3000 |
| A work's year, and setting it on several works | year | yes | yes | 1 to 3000, BCE to 4000 |
| Started, finished | day | no | no | 1000 to 3000, not after tomorrow |
| Fill an anthology by the dates saved (From, To) | a whole day | no | no | 1000 to 3000, not after tomorrow |
| The year a catalogue is searched with | year | no | no | 1 to 3000 |

3. Only figures and `/ - .` can be typed: YYYY, MM/YYYY, DD/MM/YYYY (day first), YYYY-MM and YYYY-MM-DD. A date that never was is refused with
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
- The same rule binds any other kind of control; `CLAUDE.md` carries it.
- The web app has its own component to build (issue #453).
