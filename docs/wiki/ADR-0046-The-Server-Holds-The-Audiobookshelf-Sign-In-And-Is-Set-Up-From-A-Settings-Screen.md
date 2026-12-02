# ADR-0046: The server holds the Audiobookshelf sign-in, and is set up from a settings screen

- **Status:** Accepted. The owner, 2 December 2026, on the mockup of Settings > Server > Audiobookshelf: "works". It follows the server's decision that the app sets the connection up ([Tippani ADR-0938](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0938-Audiobookshelf-Control-Goes-Through-The-Server-Audio-Downloads-And-Covers-Stay-Direct.md)).

**Decided.** Settings > Server has an Audiobookshelf row (shown once the phone is paired) that opens `lib/screens/abs_gateway_screen.dart`. The screen sets up the reader's Audiobookshelf on the Tippani server, through `AbsGatewayApi`, and has four states:

1. **Not connected.** One sentence of what it does, three fields (Server address, Username, Password) and Connect. The password is sent once and the field is emptied afterwards, whether the server accepted it or not. A refusal is shown under the password field in the server's own words and stays until the next try.
2. **Connected.** A Connected pill, "user on host", "Last sync ...: N books linked, M missing", the libraries as a checkbox list (the server offers book libraries only), Sync now and Disconnect, with a line that disconnecting keeps books and progress. Ticking a library saves at once and does not start a sync. Sync now returns at once and says "Sync started", then the status is read again quietly.
3. **Needs signing in again** (`needs_login`). A warning that Audiobookshelf stopped accepting the saved sign-in and that downloaded books still play; address and username filled in, an empty password, and Sign in.
4. **Cannot be done.** A server without the `abs-gateway` feature gets "too old, update to 3.12 or newer" and no form (and a line that the phone keeps its direct sign-in until then). A server that cannot read the connection shows its words and Try again. A server in offline mode says it will not contact Audiobookshelf.

Every message stays on screen (none is a toast). Nothing is greyed out or locked while a request runs: Connect, Sync now and Disconnect stay pressable (a second press of the one running is ignored), and library changes and Sync now go through the screen's `BackgroundQueue` in the order tapped ([ADR-0041](ADR-0041-List-Actions-Never-Lock-The-Screen.md)).

**The phone's own sign-in.** If the phone has its own direct Audiobookshelf sign-in and the server is not connected yet, the form is filled in from its address and username, and the screen says once that the server needs the password one time and will then hold the sign-in. The phone's sign-in is only read: it is not changed or removed, its tokens are never sent anywhere, and nothing else about how the app plays or downloads from Audiobookshelf changed. The password is the reader's to type, because the phone holds tokens and not the password, and the server must not be handed the phone's tokens.

**Why.** The server now owns the connection and the long-lived tokens (ADR-0938), so the place that changes it is the app's server settings, like every other server option. Filling in what the phone already knows saves typing and keeps the hand-over to one step; asking for the password again is the only way the server can sign in for itself.

**Rejected.** Sending the phone's tokens to the server so no password is needed: the server would hold a sign-in it did not make and the phone's refresh token would leave the phone. Removing the phone's direct sign-in when the server connects: the phone still needs a token for audio and a server that is down must not stop a book that is playing; that change belongs to a later step. A toast for Sync started or a failure: it vanishes before it is read.

**Costs.**

- The reader types the password once more even though the phone is already signed in.
- Until a later change uses the server's token, the phone and the server each hold a sign-in, and a changed Audiobookshelf password breaks both.
- The Bengali strings (`app.abs_gateway.*`) are not yet reviewed by a Bengali reader.
- The last-sync time reads "N min ago", "N h ago", "N days ago" from the server's UTC time and the phone's clock, so a wrong phone clock shows a wrong age.
