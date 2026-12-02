# ADR-0047: The player keeps its own encrypted copy of the server address and device token

- **Status:** Accepted. The owner, 2 December 2026, choosing between two options: "B".

**Decided.** The Kotlin side of the app (the player service and Android Auto's browse tree) keeps its own encrypted copy of the Tippani server address and the app's device token, so that it can call the server's Audiobookshelf gateway (server ADR-0938, ADR-0939) with no Dart running.

1. **A new channel call, `setServer`,** hands the native side the address and the device token. It is called when the app pairs, when the token changes and when the app starts. The copy is stored with the same Keystore-backed AES-GCM store the player already uses for Audiobookshelf sign-ins (`AbsVault.kt`).
2. **Unpairing, signing out and a rotated token clear or replace that copy at once.** A stale copy would let the player keep calling the server as a device the owner has removed.
3. **What the native side does with it.** Browse, playback sessions, bookmarks and offline-session hand-in go to `/api/integrations/abs/api/...` with the device token. Audio, downloads and covers go to Audiobookshelf directly with the short-lived token from `/api/integrations/abs/token`, fetched when the old one is about to run out.
4. **The old path does not stay as a fallback.** It is removed once the switch-over is done ([ADR-0048](ADR-0048-The-Phones-Own-Audiobookshelf-Sign-In-Is-Removed-When-The-Switch-Is-Done.md)); until then it keeps working.

**Why.** Android Auto and the lock-screen controls run with the app closed, and they are the usual way the player is used in a car. The other option, Dart handing tokens to the player on request, fails exactly then: no Dart engine, no answer, no browse.

**Rejected.** Dart passing tokens on request (fails with the app closed). Starting a Dart engine from the service on every browse (slow and heavy on a car's head unit).

**Costs.** There is now a second stored copy of the device token, in the same encrypted store as the Audiobookshelf tokens used to be. Every place that clears the Dart copy must clear the native one, and a test must prove it. The native side now needs its own server calls, error words and retry rules, which Dart already has.
