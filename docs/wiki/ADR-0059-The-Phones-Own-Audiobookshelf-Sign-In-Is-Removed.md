# ADR-0059: The phone's own Audiobookshelf sign-in is removed

- **Status:** Accepted. The owner, 4 December 2026, looking at the Audiobookshelf tab with "Or sign in on this phone only" on it: "Remove direct audiobookshelf integration completely. It will merely confuse people." This carries out [ADR-0048](ADR-0048-The-Phones-Own-Audiobookshelf-Sign-In-Is-Removed-When-The-Switch-Is-Done.md) and replaces points 1, 2 and 5 of [ADR-0058](ADR-0058-Audiobookshelf-Is-Available-Through-The-Server-Or-A-Direct-Sign-In.md).

**Decided.** Audiobookshelf (ABS) is reached through the Tippani server's gateway and no other way.

- `AbsAccount.available` is true when the server has `abs-gateway` and its Audiobookshelf connection is connected, not asking for the password again and not offline. `signedIn`, `viaGateway` and every sign-in method are gone from `AbsAccount`.
- The password sign-in, the browser sign-in (PKCE), the `tippani://oauth/abs` link and its intent filter, the phone's copy of the ABS tokens (`abs_token_store.dart`) and the app's own progress sync (`progress_sync.dart`, the server does it) are deleted. The Audiobookshelf tab no longer has a form; it says whether Audiobookshelf is connected through the server and opens the server's Audiobookshelf settings.
- `AbsClient` is an abstract parser over one method, `authed`; `GatewayAbsClient` is its only implementation.
- On the native side the player's connection store reads nothing and writes nothing, so every call goes through the gateway, and the app deletes the `abs.<account>` entries that an earlier version kept in the Keystore vault when it opens. The vault keeps the server address and device token ([ADR-0047](ADR-0047-The-Player-Keeps-Its-Own-Encrypted-Copy-Of-The-Server-Address-And-Token.md)). The `refreshTokens` call is gone; `setAccount` stays because it chooses whose downloads and bookmarks the player keeps.

**Why.** Two ways of signing in to one service asked the reader which to use, and the answer was always the server's. One path is one thing to explain, test and keep right.

**Costs.** A server older than 3.12, or one that is not connected to Audiobookshelf, leaves the phone with no Audiobookshelf route; downloaded books still play. Anyone who used only the phone's sign-in must connect the server first (Settings > Server > Audiobookshelf).

**Not done.** `AbsNet.kt` still carries the dead direct-refresh code behind a store that is always empty. Taking it out needs a build of the native side, which this change did not have (CI compiles it).
