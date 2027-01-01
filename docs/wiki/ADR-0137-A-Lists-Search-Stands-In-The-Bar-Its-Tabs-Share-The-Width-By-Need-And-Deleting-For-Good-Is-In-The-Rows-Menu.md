# ADR-0137: A list's search stands in the bar, its tabs share the width by need, and deleting for good is in the row's menu

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #336. Extends
  [ADR-0134](ADR-0134-A-Download-Says-How-It-Stands-In-Words-Apart-From-What-Deletes-It-And-The-Listening-Lists-Are-Cards.md) and keeps
  [ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md): what deletes is red and asks first.

**What was decided.**

1. **The search of Tags, People and characters, and Details and duplicates is one pill in the bar** (`BarSearch`). Every search pill,
   Home's and Boards' too, has a hairline round it, so it can be told from what it stands on in the dark. Home's stays on the page, which
   has no bar.
2. **Tabs that name a count share the width by need** (`SharingTabs`): each is as wide as its words and the spare room is divided between
   them, clear of the bar's round corners. Where they cannot fit they scroll under the sideways fade.
3. **The rows of People and characters, Details and duplicates, the Bin and Source files are `RowCard`s.**
4. **In the Bin, Restore is one press and "Delete for good" is in the row's menu.** Emptying the whole bin is the words "Empty bin" in
   the bar.

**Why.** A search in three shapes read as three controls; equal tabs cut "Attached (2)" while "Add" stood in empty space; and the same red
bin glyph meant "delete this one" on each row and "delete everything" above them, with Restore beside it.

**Consequences.** Deleting one thing for good takes a press more. A new list with a search or counted tabs uses these two widgets.
