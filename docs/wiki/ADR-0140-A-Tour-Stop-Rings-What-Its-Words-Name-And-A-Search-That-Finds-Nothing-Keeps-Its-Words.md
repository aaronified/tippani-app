# ADR-0140: A tour stop rings what its words name, and a search that finds nothing keeps its words to change

- **Status:** Accepted and built. A review of the first-run tour, Find a cover online, Link a source and What the web says (issue #339)
  found rings on the wrong control, a search with no way to search again, and a dead button that looked live.

## Decision

1. **A tour stop rings the thing its title names**, with that thing's page showing: the tab for Home, Boards, Downloads and Settings,
   the page's name for Anthologies, the Server row and the Servers and sync row for the two server stops. A row below the fold is
   scrolled up first. A ring on a tab stays inside the floating bar, and any other stays on the screen.
2. **The tour's card stays put.** It stands on one line above the add button and the tabs, and moves only if it would cover its ring.
   Skip is at its left, Back and Next at its right.
3. **A catalogue search is a form**: a field per word searched by, each the page's width and growing to show all of it, with Search as
   a filled button under them. Nothing found is the app's empty state, with what to try.
4. **Find it online shows that form once a search finds nothing or fails**, under its own name. "Which one is it?" is asked only where
   there are answers to pick from. The words typed are searched by and never saved to the work.
5. **A button with no press is greyed and flat**, in both forms of the floating button.

## Why not

- **One stop for two names on one tab.** Merging the stops that shared a ring leaves the second thing unshown. Each has a control of
  its own to ring.
- **The form over the matches too.** It would push the matches down, and with matches there is something to do already.
- **Hiding the button until something is ticked.** The greyed button says the page has an Apply, and why it is not ready.
