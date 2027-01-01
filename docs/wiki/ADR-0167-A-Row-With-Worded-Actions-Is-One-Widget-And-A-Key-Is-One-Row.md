# ADR-0167: A row with worded actions is one widget, and a key is one row

- **Status:** Accepted and built. Tested in widget tests; **not verified on a phone.**

The second review of the app's screens found the same keys drawn two ways. On Book and film lookups (the phone's keys,
[ADR-0155](ADR-0155-The-Suppliers-Keys-Are-Kept-On-The-Phone-And-An-Admins-Are-Kept-In-Step-With-The-Servers.md)) a key was a card with its state, an empty band, and
"Add" or "Replace" and "Clear" in words under it. On Metadata sources (the server's keys) the same key was a row with a pencil, and
clearing meant saving an empty box. Library folders had the empty band too, over a lone "Remove".

**Decided.**

1. **`ActionRowCard` (`lib/widgets/action_row.dart`) is the row with worded actions**: a name, a line under it, and what can be done
   in words at the end of the same line. At large text the words go under the name, where they would squeeze it into a column.
2. **`KeyRow` is a key wherever one is shown**: "Add" while nothing is saved, then "Replace" and "Clear", and pressing the row is
   Add or Replace. Both key screens use it, so the server's keys gain "Clear", which asks first, as the phone's does.
3. **A press that takes something away is in the danger colour**: "Clear", a folder's "Remove", and the button that confirms it.

**Rejected.** The pencil for both, with clearing inside the edit: the words were chosen for the phone's keys because a key is never
shown, so "Replace" says more than a pencil over a box that opens empty, and a saved key could then only be cleared by saving nothing.
Keeping the buttons under the row at every size: that is the empty band the review found.
