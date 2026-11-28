# lib/listen/abs

Talking to one Audiobookshelf server, as one signed-in user. Pure Dart, no Flutter, so every file here is tested without a device.

- `abs_client.dart`: `AbsClient`. Checks an address (`/status`), signs in with a password or finishes a browser sign-in, keeps the token pair fresh, and asks for libraries, books, progress, play sessions and bookmarks. Refresh tokens rotate, so only one refresh runs at a time and every waiting call shares it. An expired access token is refreshed once and the call repeated. Failures are an `AbsFailure`; the words for the reader are chosen where they are shown.
- `abs_models.dart`: the small, forgiving shapes (`AbsStatus`, `AbsTokens`, `AbsBook`, `AbsBookDetail`, `AbsPlaySession`, `AbsBookmark`, `AbsMe`, ...). A missing or null field becomes an empty value. Read from the owner's server, 2.37.2.
- `pkce.dart`: the PKCE verifier, challenge and `state` for the browser sign-in.
- `abs_account.dart`: `AbsAccount`, the signed-in server for the Tippani account in use. It checks an address, signs in by password (one attempt, never looped), starts a browser sign-in, and finishes it when `tippani://oauth/abs` comes back. It refuses plain `http` to a host outside a private network before any password or code is sent. It hands out a client that writes every rotated token pair back to the vault.
- `abs_flow.dart`: the browser sign-in in progress (address, `state`, verifier, session cookie, start time), kept in the vault so a process kill while the person is in the browser does not lose it. The link is used only while a flow is pending, under ten minutes old, and only with the `state` that was sent; any other link is ignored, because another app can claim the same scheme.

Things the code relies on, measured on the owner's server: ABS answers many writes with a bare `OK` (not JSON); a bookmark is keyed by its whole second, so two in one second are one; a track streams with an `Authorization: Bearer` header and a `Range` header, with no token in the address; failed logins share one bucket for every client, so a login is never retried in a loop.

Tests: `test/listen/`, using the in-memory server in `test/support/fake_abs.dart`.

## Where the sign-in is kept

- `abs_token_store.dart`: `AbsConnection` (server address plus tokens), the `AbsTokenStore` interface, `VaultAbsTokenStore` (the real one, over a method channel) and `MemoryAbsTokenStore` (tests). One entry per Tippani account id, so accounts on one phone never see each other's.
- The other half is `android/app/src/main/kotlin/io/github/aaronified/tippani/AbsVault.kt`: an AES-GCM key in the Android Keystore encrypts each entry. It is native on purpose. ABS refresh tokens rotate, so only one side may refresh, and the player service has to do it with the app closed and no Dart engine (Android Auto). Dart reads the tokens from the vault and writes new ones back; it keeps no copy.
- If the Keystore key is lost, the entry reads as empty and the person signs in again.
