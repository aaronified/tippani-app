# ADR-0036: Listening is native, and the Audiobookshelf sign-in lives in the Keystore vault

- **Status:** Accepted and built; the Audiobookshelf sign-in in the vault was removed by [ADR-0059](ADR-0059-The-Phones-Own-Audiobookshelf-Sign-In-Is-Removed.md) ([Plan: listen, read and bookmark](Plan-Listen.md), Audiobookshelf only)
- **The owner, 28 November 2026:** "i need full abs along with widgets and android auto and whisper transcription (use phone's speech to text service if that exists, whisper is fallback and the download will be optional."

**What was decided.**

| Piece | Decision |
|---|---|
| The player | A Kotlin Media3 service (`listen/`). Android Auto binds it with the phone locked and no Flutter engine running, so the player, its browse tree, resumption, bookmarks, downloads, clips and the home-screen widgets are native. Dart draws the screens and mirrors the service's snapshots through `ListenController` |
| The sign-in | One encrypted entry per Tippani account in `AbsVault` (an AES-GCM key in the Android Keystore wraps it). It is native because Audiobookshelf's refresh token rotates and works once: exactly one side may refresh, and only the service can do it with the app closed. Dart asks the service (`refreshTokens`) and never refreshes itself on the phone |
| A lost key | The entry reads as empty and the person signs in again. It is never an error |
| The browser sign-in | PKCE and `state`, kept in the vault so a process kill while the person is in the browser loses nothing. The `tippani://oauth/abs` link is used only while a flow this app started is pending, under ten minutes old, and with the `state` it sent. Flutter's own deep-link handling is off, because it would push the link as a page nobody defined |
| Words for a bookmark | The phone's own speech service first (on-device where it exists; online only if the person allows it), Whisper later as an optional download. Transcription runs on a charger or when Pending imports opens, never below 15% battery |
| Mirroring | Editions live in `editions.db` beside the library, so the library's schema and migrations are untouched |

**Rejected.**

| Option | Why not |
|---|---|
| `audio_service` and `just_audio` | Needs the Dart engine for the car; browse depth and custom actions unverified |
| Tokens in `flutter_secure_storage` | A Dart plugin: the service cannot read it with no Dart running, and two refreshers would spend the one-use refresh token |
| Both sides refresh | A rotated token used twice signs the listener out |
| Editions as a table in `library.db` | A migration and a change to the store's interface for no caller outside the mirror |

**Not verified on a device when this was written.** Android Auto on a head unit, the Keystore round trip, the user-initiated download job, whether the phone's speech service takes file audio, and the widgets on a launcher. They are owner-run checks, listed in the pull requests.
