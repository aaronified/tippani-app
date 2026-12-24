# ADR-0123: Where the phone stands with its server is answered in one place

- **Status:** Accepted and built; amended by [ADR-0138](ADR-0138-Pairing-Offline-And-An-Old-Server-Are-Each-Said-Once-With-What-To-Do.md) (decisions 4 and 6: a greyed row names the card's version, and the words for an unpaired phone). Builds on [ADR-0122](ADR-0122-A-Lost-Server-Is-A-Strip-At-The-Top-And-Its-Return-Is-One-Toast.md)
  (the link lost or failing, whose words it keeps) and the server's `min_app_version` (Tippani ADR-0979, server PR 148). Review finding
  F-020 (issue #253): an unpaired phone's card said "Connected (version 3.6.2)" beside "Pair this phone"; on a server too old for most of the
  app the card said "Connected" with no warning while the Servers rows said "Update your Tippani server to 3.12 or newer", "… 3.13 …", or
  "Update your Tippani server." with no version at all, and every row could still be pressed. The direction: one source of truth for paired,
  connected and too old; the card says which version is needed; rows that cannot work are marked. The owner asked for both halves, the
  server's and the app's.

## Decision

1. **One answer.** `AppController.status` (`serverStatusOf` in `lib/api/server_standing.dart`) says where the phone stands, in this order:
   no server; being asked; not asked yet; the question failed; the link lost or failing (ADR-0122), which outranks everything the last good
   answer said; a screen showing the phone's copy; the app too old for the server; the server too old for the app; not paired; paired and
   lacking something the app offers (*outdated*); connected. `serverStatusLine` turns it into the card's one line, and the Settings card and
   the server page of Home both draw it. "Connected (version …)" is said only in the last case.
2. **The server says what it can do; the app keeps which release brought it.** `ServerFeature` is the app's one table: the Audiobookshelf
   gateway (`abs-gateway`, 3.12), the speech models (`speech-models`, 3.12), translation (`translate`, which the list names only while it
   is switched on, or API revision 19, 3.14), Grimmory (`grimmory-sync`, 3.16), Grimmory's files (`grimmory-files`, 3.17) and KOReader's
   setup (`koreader-setup`, 3.19), read from the server's tags. Whether a server has one is always its own `features` list
   (`Capabilities.has`); the release is used only for the words. The server keeps no such map, and a server too old for a feature could not
   name the release that brings it (Tippani ADR-0979).
3. **The card names the version.** A paired server that lacks any of them says "Tippani 3.6.2. Parts of this app need 3.19 or newer: update
   the server." (the newest release among the missing ones) beside the warning mark, in the ordinary colour, with Check again: nothing
   failed, and the danger red is kept for what did.
4. **A row whose feature the server lacks is greyed out and does nothing**, and says the one sentence "Update your Tippani server to {version}
   or newer." with its version from the table: Audiobookshelf, Grimmory, KOReader and Readest, Speech models, and the admin's Translation.
   The screens behind them, the speech check and a book file's failed download say the same version from the same table. A server not asked
   yet greys out nothing: an unanswered question is not "lacks". Audiobooks says the sentence in place of "Connect it on your Tippani
   server" and drops the button that would open a form only repeating it.
5. **The app too old is a different sentence.** A server whose `min_app_version` is above this build's own version (`appVersion`,
   `lib/harness/version.dart`) is `Compatibility.appTooOld`, as a too-high `min_client_revision` already was: the card says "This server
   needs version {needs} of the app or newer. Update the app." in the danger colour, and the connect screen refuses it with the same words.
   A missing value, or one that is not `x.y.z` (a word, a number, four parts), is no minimum: a server that may well work is not refused
   over a field it filled in badly.
6. **Not paired is said as such.** An answering server and an unpaired phone: "Tippani 3.6.2 answers here. This phone is not paired with
   it yet.", above the Pair this phone row, and never "Connected".

## Why not

- **A feature-to-version map from the server.** The server has no record of which release brought each feature, turning `features` into a
  map would break every installed app, and an old server is exactly the one that cannot say what a newer one would add.
- **The rows hidden rather than greyed.** A row that disappears teaches nothing; a greyed row with its version says what to do.
- **The danger red for an outdated server.** Every read works; red is for something failing, and a card red for months while the reader
  has no reason to update would teach them to stop reading it.
- **Each screen keeping its own version.** That is how 3.12, 3.13 and no version at all came to sit side by side; 3.13 for the speech
  models was also wrong, the feature arrived in 3.12.
