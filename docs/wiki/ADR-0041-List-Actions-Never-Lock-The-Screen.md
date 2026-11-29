# ADR-0041: A list action never locks the screen

- **Status:** Accepted. The owner, 29 November 2026, on Import and checks (Stray marks): "each time I change anything, the page refreshes, and until that refresh ends, user cannot fix or ignore anything else (all buttons are greyed out). That is a bad UX. If you need to resync, do that in the background, and let the user do whatever (queue all for that background job)." And: "This is the decision for all such cases."

**Decided.** On every screen where the reader answers rows of a list (fix, ignore, accept, approve, discard, delete, merge, rename), an answer shows its effect at once and the server's part is done behind the screen:

1. The rows the reader answered leave the list (or take their new name) before the server has said anything.
2. The server calls go into one queue per screen (`BackgroundQueue`, `lib/screens/background_queue.dart`) and run one at a time, in the order asked for. A reader who answers twenty rows in a row has queued twenty calls, not waited twenty times.
3. When the queue is empty the screen reads its list again once, quietly: the old list stays on screen until the answer lands, and a hidden row stays hidden until a read that began after its call finished has come back, so it cannot flicker back in.
4. A call that fails puts its rows back (or the next read does) and says why, in the server's words. The queue goes on with the rest.
5. Nothing is greyed out and no list is swapped for a spinner while this goes on. A thin progress line at the top may show that work is going; it never blocks, and a determinate one shows how far an approval has got.

A spinner is still right for the first load of a screen and for switching it to a different set of data (the Ignored view, another file). The approval of imported quotes no longer opens a dialog that cannot be dismissed.

**Where it applies now.** Import and checks: Stray marks, Corrections, Times and places; Pending imports (approve, discard, edit, move); Tags (delete, merge, rename). Conflicts already worked on one row at a time. Screens that run one operation and nothing else (Backup, Updates, the Jobs page) are not lists and are unchanged. A new list screen follows this rule from the start.

**Costs.** For a moment the screen can show something the server has not confirmed. The queue's order and the quiet read bring it back in line, and a refusal restores the rows, so the cost is a brief flicker in the rare failing case, not a wrong state. Counts that depend on the server (the badges on the tabs) follow the next read.
