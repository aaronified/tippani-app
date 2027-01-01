# ADR-0133: Pending import's bars stand under the list, and a long sheet's answers stay at its foot

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #329. Replaces the worded floating
  button of [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md) decision 4 on Pending
  import only.

**What was decided.**

1. **Approve all is in a bar under the list.** With nothing ticked, the bar says that ticking quotes approves only some, and holds an
   outlined "Approve all" with its count. With rows ticked, the selection's bar takes its place. Neither lies over a row.
2. **A sheet that edits imported quotes keeps its name at the top and Cancel and Save (or its own action) at its foot.** The fields scroll
   between them.
3. **A bottom sheet that may take the full height uses the safe area**, so its handle and title stay below the status bar.
   `tall_sheet_rule_test.dart` holds this for every sheet.

**Why.** The floating button lay over notes and quotes, and made accepting everything unread the most prominent press on the screen. Save
was at the end of a long form, cut by the screen's edge, with no way out but Back or a swipe.

**Consequences.** The list is shorter by the bar's height. A new sheet with `isScrollControlled: true` has to pass `useSafeArea: true` or the
test fails.
