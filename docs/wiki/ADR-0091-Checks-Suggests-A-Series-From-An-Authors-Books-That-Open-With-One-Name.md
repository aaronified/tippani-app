# ADR-0091: Checks suggests a series from an author's books that open with one name

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 10 December 2026: "In checks, add a series suggestion as well (based on author and book name, both must be similar)"; and on 11 December: "The series suggestion in Checks: build".

**What was decided.**

1. **A Series tab in Checks**, beside Duplicates, with a count badge. Each card names the series, the author, and the books in the order they will be numbered, with Accept, Rename and Not a series.
2. **What counts as a suggestion.** Books on the phone by one author (the first named, spelling, case, accents and the order of the name ignored, so "Leblanc, Maurice" and "Maurice Leblanc" are one) whose titles open with the same words. A leading article is not part of the name. The name is the longest opening every one of them shares, minus trailing "and", "of" and the like. A single opening word must be at least four letters and not a filler word. At least **three books**, or **two when one of them is already in the series**; something must be left to do. Only books are suggested.
3. **A book already in another series is left out**, never pulled out of it. Books already in this series keep their number; the others take the next free whole numbers in order: a number in the title, then year, then title.
4. **Nothing changes until Accept.** Accept sets the series and its number for each book not already in it, on the server (`setSeries`, which writes only those two fields onto the server's record) and then on the phone. A book can be taken out of a suggestion first, and Rename changes the name. **It needs the server**: the series is kept there, and the next sync would otherwise undo it.
5. **Not a series is remembered** on the phone by author and name, and is not offered again however the books change.

**Not built.** Books of the same series that share no word in their titles (the mockup's "813" under Arsène Lupin) are not found: that needs a source's own series data, which Grimmory already supplies and which the phone already shows. Authors joined with commas are read as one person.

**Tests.** `test/library/series_suggestions_test.dart` (the rules above, including "the same opening under different authors is not a series") and `test/screens/series_tab_test.dart` (Accept writes the server and the phone and skips a book left out; Not a series stays gone). Mutation-checked: ignoring the author, skipping the left-out filter and not remembering a dismissal each fail a test.
