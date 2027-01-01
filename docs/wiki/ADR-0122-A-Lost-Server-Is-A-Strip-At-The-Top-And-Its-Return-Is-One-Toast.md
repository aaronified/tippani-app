# ADR-0122: A lost server is a strip at the top, and its return is one toast

- **Status:** Accepted and built; amended by [ADR-0138](ADR-0138-Pairing-Offline-And-An-Old-Server-Are-Each-Said-Once-With-What-To-Do.md) (the strip's words and size, a Try again on it, and popups carry it). Amends [ADR-0033](ADR-0033-The-Broken-Link-Is-One-Mark-And-One-Toast.md), whose mark and once-per-awake
  toast stay. Review finding F-018 (issue #251): with the server unreachable or every read failing, Home and the shelves looked healthy, and
  Settings said "Connected (version …)" in the healthy grey while every read was answered 500. Asked whether to add an offline strip and an
  error-coloured server card, the owner, December 2026: *"Yes. But it should be dismissable. And upon connection again, add a toast."*

## Decision

1. **The link is learnt from the app's own requests.** `OfflineCache.link` (`ServerLink`: answering, unreachable, failing) is set by every
   request a paired client makes (`ApiClient._checked`): no network or too slow is unreachable, a 5xx is failing, any other answer, a refusal
   included, is answering. The question "what are you" goes through no paired client, so `AppController.refresh` tells it what it learnt: a
   failure to reach is unreachable, and an answer clears unreachable only, since the door opening says nothing of the reads behind it. Nothing
   asks on a clock: the state moves only when a request the app was making anyway, or the reader's Try again, comes back.
   ADR-0033's `servedFrom` was set only when a kept copy was served, so a screen with no copy (Home, the shelves, which draw the phone's own
   library) never learnt the server was gone; that is the gap this closes.
2. **The strip** (`OfflineStrip`, `lib/screens/server_link.dart`) is a row of the top's one surface (ADR-0121): the last row of the Boards
   header's `TopBarUnit` and of a shelf shown on its own, and on Home, whose top holds nothing else, a `TopBarUnit` of its own
   (`OfflineStrip.alone`). It says "This phone cannot reach the server. What you see is what is on this phone." or, for a server answering
   with errors, "The server is answering with errors. …", beside the broken-link glyph in the danger colour, in the quiet grey of a note. It
   wraps rather than clips, and the page starts under the top at whatever height that comes to (`UnderTopBar` measures it), at 150% and in
   Bengali.
3. **It can be put away.** Its ✕ ("Hide this note") hides it until the server has answered again and is lost once more
   (`OfflineCache.stripHidden`, cleared on the move from answering to trouble). It is not kept across a restart.
4. **The way back is one toast**, "Back online. The server is answering again.", shown by `ServerLinkToast` when the link moves from
   unreachable or failing to answering, whether the strip was put away or not. A server that never went away says nothing.
5. **The Settings card never says "Connected" while the reads fail.** When the question failed, or the last request could not reach the
   server or was answered with a failure, or a screen is showing the phone's copy, the healthy line is replaced by a sentence in the danger
   colour (`colorScheme.error`, made the danger red by `lib/theme/danger.dart`), with the warning mark and a Try again that asks the server,
   the account and the library's sync again. The "Check again" row under it is not drawn while the card carries its own Try again.
6. **An answer clears a copy drawn because the server could not be reached** (ADR-0033's "a read that succeeded is proof the link is up",
   now true of every request, not only the kept ones), so the mark is not left standing beside the toast that says the server is back. A
   copy drawn because the server refused the refresh stays: that was the server's word.
7. **A person the server does not know** says "Nobody Known is not in your library yet." when the phone is paired; unpaired it keeps the
   sentence that names pairing.

## Why not

- **A timer that asks the server while it is lost.** The repo wakes on no clock; the next request the app makes anyway (a sync on a change,
  the app coming back, the network returning) or the reader's Try again is when the way back is learnt.
- **The strip on every screen.** ADR-0033 rejected that for good reasons, and a screen opened over the tabs already wears the mark in its
  bar. The strip is where the reader reads the library: Home and the shelves.
- **A dismissal that lasts.** A strip put away for good would leave the next outage as silent as F-018 found it.
- **An answer to the question "what are you" clearing everything.** A server whose database is broken still answers it; that is the 500
  case the review photographed.
