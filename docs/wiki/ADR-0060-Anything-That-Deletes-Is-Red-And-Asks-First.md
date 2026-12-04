# ADR-0060: Anything that deletes or discards is drawn in the error colour and asks first

- **Status:** Accepted. The owner, 4 December 2026, over a book page where "Downloaded (949 MB). Press to delete" and "Downloading... 86%. Press to stop" looked like plain actions and acted at once: "All delete type stuff must be in alert colour (usually some shade of red) and ask for confirmation."

**Decided.** Every control that deletes, removes, discards, stops-and-throws-away, clears, forgets or unpairs something:

1. is drawn in the theme's error colour (`dangerOutlinedStyle` and `dangerColor` in `lib/theme/danger.dart`; the filled button of a dialog is `confirmDialog(..., danger: true)`), and
2. asks first, in a dialog that says what goes and what stays, and does nothing until the destructive button is pressed. Cancel leaves everything as it was.

A control that only closes, hides or navigates is not destructive and stays plain. The cross on a form is the discarding half of the tick/cross pair and is red by the existing rule.

**Why.** A red, confirmed action cannot be mistaken for a plain one, and a press made by accident costs nothing. The book page proved both gaps at once: two different actions drawn alike, and 949 MB gone on one press.

**Where it started.** The download buttons on a book page and the Downloads list (`download_actions.dart`). Stopping a download removes what was fetched, and the question says so.
