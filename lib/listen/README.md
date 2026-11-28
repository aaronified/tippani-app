# lib/listen

Listening to audiobooks from a self-hosted Audiobookshelf (ABS) server. The folder grows one piece at a time, each with its own tests.

- [abs/](abs/README.md): the client for one ABS server, the shapes it answers with, the sign-in and where it is kept.
- `deep_links.dart`: the `tippani://` links Android hands the app, over a channel of MainActivity's own (the manifest turns Flutter's deep-link route handling off, because that would push the link as a page nobody defined). It is how a browser sign-in comes back.

The screens are `lib/screens/libraries_screen.dart` (Settings > Libraries) and `lib/screens/abs_screen.dart` (the address, the sign-in and sign-out).

The plan is the wiki's `Plan-Listen`. Offline audio, widgets and the full Android Auto tree come after playback and are not built yet.

## The native player

Playback is native Kotlin (`android/app/src/main/kotlin/io/github/aaronified/tippani/listen/`), so it works with no Flutter engine. Dart talks to it over two channels. Positions are seconds in the whole book everywhere.

**MethodChannel `io.github.aaronified.tippani/listen`.** Arguments are maps; `account` is the `AbsVault` account id.

| Method | Arguments | Returns |
|---|---|---|
| `setAccount` | `account` | `true`. The service reads this account's vault entry, also when Dart is dead. |
| `refreshTokens` | `account`, `stale` | The vault JSON after ensuring a fresh pair. If the stored access token is not `stale` it is returned with no request; otherwise one refresh runs under the mutex. Throws `PlatformException` code `unauthorised` when the refresh token is refused while online, `network` otherwise. Dart never refreshes. |
| `play` | `itemId`, `title`, `author`, `coverUrl?`, `startSeconds?` | `true`. Starts at `startSeconds`, else the server's start time; under 5 s left starts at 0; an item already loaded just resumes. Errors use the codes `unauthorised`, `network`, `server`, `other`. |
| `pause`, `resume`, `stop` | none | `true`. `stop` sends a last sync and closes the session; the book stays loaded, paused. |
| `seek` | `seconds` | `true` |
| `jump` | `seconds` (signed) | `true` |
| `skipChapter` | `direction` (1 or -1) | `true` |
| `setSpeed` | `speed` | `true` |
| `setSleepTimer` | `minutes?`, `endOfChapter?` | `true` |
| `adjustSleepTimer` | `deltaMinutes` | `true` |
| `cancelSleepTimer` | none | `true` |
| `addBookmark` | `title?` | `{time: int, title: String, createdAt: int}`. The default title is the date and time ("MMM dd, yyyy HH:mm"). It is written to the native queue first, then sent; one that cannot be sent waits for the next play, resume or network return. Error `not_playing` when no book is loaded. |
| `setSettings` | `jumpBackSeconds`, `jumpForwardSeconds`, `disableAutoRewind`, `disableFade`, `chapterTrack` | `true` |
| `snapshot` | none | The state map below, or `null` when the service has no book. |

**EventChannel `io.github.aaronified.tippani/listen_state`.** The state map is sent on every change and once a second while playing:

`itemId`, `title`, `author`, `coverUrl`, `playing`, `buffering`, `positionSeconds` (double), `durationSeconds` (double), `chapterIndex` (int, -1 when the book has no chapters), `chapters` (`[{title, start, end}]` in seconds, empty with no chapters), `speed`, `sleepRemainingSeconds` (int or null), `sleepEndOfChapter`, `syncFailed` (two failed syncs in a row), `playMethod` (`direct`, `transcode` or `local`), `error` (null, `unauthorised`, `network`, `server` or `other`) and `bookmarkedNow` (a bookmark exists at the current second).

A refused refresh sets `error` to `unauthorised`; a network failure never does. Not part of this version: downloads and offline files, clips, transcription, widgets, the four-tab Android Auto tree.
