# ADR-0104: Readest keeps its place in step through the server's kosync

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 14 December 2026, after ADR-0103: "Progress sync is needed."

**What was decided.** The server now speaks the kosync protocol to Readest over the same place a KOReader plugin saves (the server's ADR-0975). The app's part is the credential: **Settings > Servers and sync > KOReader** has a **Readest** block with **Make a Readest password**. It makes a pairing code and claims it at once under the name Readest, then shows the three things Readest's KOReader sync settings ask for: the server address followed by `/api/kosync`, the username, and the password, each with a Copy button. The password is shown once and lives only in that screen: the server keeps a hash. The block is not drawn when the server lacks the `kosync` feature. Readest then appears in the device list with the other credentials.

**Rejected.** Typing the pairing code into Readest: Readest cannot claim it. Showing the password again later: it is not recoverable. A second credential kind for Readest: it is the plugin's own kind.

**Not done.** Revoking the Readest credential is where the other devices' is (the web). Not run against a real Readest, and the menu path inside Readest is not named because it was not read from a running copy.
