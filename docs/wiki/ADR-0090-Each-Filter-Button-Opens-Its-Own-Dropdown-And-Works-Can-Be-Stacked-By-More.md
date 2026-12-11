# ADR-0090: Each filter button opens its own dropdown, the Filters sheet is redrawn, and a shelf can be stacked by more

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built, apart from what is listed under "Not built". The owner, 10 December 2026: "why does everything open the filters page? Some can have the dropdown that the mockup drew", "The filter page looks really bad. Add line breaks and buttons and pills", and "There should be other stacking options, like, for authors (each author will be there separately for multiple authors), era, decades, language"; and on 11 December: "Build the library filter too", choosing the Library Stacks And Filters mockup.
- **Changes:** ADR-0074 decision 8 (every dock button opened the sheet).

**What was decided.**

1. **A dock button for one filter (File type, Status, Era, Rating, Kind) opens a dropdown under itself** holding only that filter, its choices as pills with counts, a Clear button and a button that says how many works the choice gives. It uses the detail popups' frame (`showAnchoredPopup`), so it opens, places and closes as they do. The **Filters** button alone opens the sheet.
2. **The sheet is redrawn.** A header with the count the filters give now in large type ("38 of 522 works") and a removable chip for each choice made; each filter is its own section, with an icon, a heading and a rule above it; and two real buttons at the foot, Clear and Show N. The dropdown and the sheet are one widget (`WorkFilterSheet`, with `only` set for the dropdown), so a choice means the same in both.
3. **Group by gains Era and Series**, beside None, Author or maker, Decade, Where I am with it, Genre and Language. Era uses ADR-0074's seven steps; Series is the series name without its number, and works with none are last.
4. **A work with several authors is in the group of each.** A credit is split as the server splits it, with the separators the reader chose in Settings (`creditSeparators`: comma, semicolon, `&`, "and", or none; the server keeps the choice, so the app and the web agree). "Terry Pratchett & Neil Gaiman" puts Good Omens under both. The rules are the server's (`SplitCredits`): "and" splits only in a list or between names of two words or more, Jr., Sr. and Inc. stay with the name before them, "et al" is dropped. A library that writes "Last, First" turns the comma off there, as it does on the web.

**Not wanted.** Stacking by Publisher and by File type, which the mockup also drew. The owner, 11 December 2026: "Stack by Publisher and by File type: not needed."

**Not built.**

**Tests.** `test/library/work_filter_dropdown_test.dart`: a dock button opens its one filter with no sheet header, the Filters button opens everything with the live count and chips, an author credit of two names files under both, and Era and Series group as named. Mutation-checked: making the credit one name, and making the dropdown draw the sheet's header, each fail a test.
