# ADR-0048: The phone's own Audiobookshelf sign-in is removed when the switch is done

- **Status:** Accepted. The owner, 2 December 2026, choosing between keeping the old sign-in as a fallback for one release and removing it as soon as the switch-over is done: "B" (remove it).

**Decided.** When browse, playback sessions, bookmarks, progress and the player (including Android Auto) all go through the Tippani server's gateway, the phone's own way of signing in to Audiobookshelf (ABS) is removed in the same series of changes:

- the password and browser (PKCE) sign-in and its callback handling (`abs_flow.dart`, `pkce.dart`, the `tippani://oauth/abs` link, `AbsAccount` sign-in);
- the phone's copy of the ABS refresh token, the native refresh and `AbsVault.kt`'s ABS entries;
- the app's own progress sync with ABS (`progress_sync.dart`), because the server does it.

Until that point nothing is removed, and each switched piece keeps the old path working so the app is never half-switched. After it, the app needs a server that has the `abs-gateway` feature (server 3.12 or newer). An older server gets the plain message from the Audiobookshelf screen, and the app cannot reach ABS until the server is updated.

**One-time step for existing users.** The screen from [ADR-0046](ADR-0046-The-Server-Holds-The-Audiobookshelf-Sign-In-And-Is-Set-Up-From-A-Settings-Screen.md) asks for the ABS password once and connects the server. The update that removes the old sign-in must not run before that has happened for this phone; if the phone still holds an ABS sign-in and the server is not connected, the app says so and asks for the password first, and keeps the old sign-in until it has.

**Why.** One path to test and keep right, not two. A fallback would keep the ABS tokens on the phone, which is what the move to the server is meant to end.

**Rejected.** A one-release fallback: more code and more states, and a way for the phone and the server to disagree about progress while both are signed in.

**Costs.** Anyone on an older server must update it before the app can use Audiobookshelf again. A server that cannot reach ABS leaves the phone with no direct route; downloaded books still play.
