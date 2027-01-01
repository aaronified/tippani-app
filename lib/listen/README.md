# lib/listen

Listening to audiobooks from a self-hosted Audiobookshelf (ABS) server. The folder grows one piece at a time, each with its own tests.

- [abs/](abs/README.md): the client for one ABS server (reached through the Tippani server), and the shapes it answers with.
- [portion/](portion/README.md): choosing the part of a bookmark clip that becomes the quote, which chapter it is filed under, and the quote's audio fields.

The screens are `lib/screens/server_tab.dart` (the Server tab: Tippani and Audiobookshelf as tabs) and `lib/screens/libraries_screen.dart` (its Audiobookshelf tab). The phone's own sign-in here is separate from the one the Tippani server holds, which is set up in `lib/screens/abs_gateway_screen.dart` ([ADR-0046](../../docs/wiki/ADR-0046-The-Server-Holds-The-Audiobookshelf-Sign-In-And-Is-Set-Up-From-A-Settings-Screen.md)); the phone's sign-in is left as it is, and the screens ask `AbsAccount.available` (own sign-in or the server route) rather than `signedIn` ([ADR-0058](../../docs/wiki/ADR-0058-Audiobookshelf-Is-Available-Through-The-Server-Or-A-Direct-Sign-In.md)); `listen_scope.dart` also carries the action that opens the server's Audiobookshelf settings.

The plan is the wiki's `Plan-Listen`. Offline audio, widgets and the full Android Auto tree come after playback and are not built yet.

## The native player

Playback is native Kotlin (`android/app/src/main/kotlin/io/github/aaronified/tippani/listen/`), so it works with no Flutter engine. Dart talks to it over two channels. Positions are seconds in the whole book everywhere.

**MethodChannel `io.github.aaronified.tippani/listen`.** Arguments are maps; `account` is the Tippani account id.

| Method | Arguments | Returns |
|---|---|---|
| `setAccount` | `account` | `true`. The service keeps this account's downloads and bookmarks, also when Dart is dead. |
| `play` | `itemId`, `title`, `author`, `coverUrl?`, `startSeconds?` | `true`. Starts at `startSeconds`, else the server's start time; under 5 s left starts at 0; an item already loaded just resumes. Errors use the codes `unauthorised`, `network`, `server`, `other`. |
| `pause`, `resume`, `stop` | none | `true`. `stop` sends a last sync and closes the session; the book stays loaded, paused. |
| `seek` | `seconds` | `true` |
| `jump` | `seconds` (signed) | `true` |
| `skipChapter` | `direction` (1 or -1) | `true` |
| `setSpeed` | `speed` | `true` |
| `setSleepTimer` | `minutes?`, `endOfChapter?` | `true` |
| `adjustSleepTimer` | `deltaMinutes` | `true` |
| `cancelSleepTimer` | none | `true` |
| `addBookmark` | `title?` | `{time: int, title: String, createdAt: int}`. The default title is the date and time ("d MMMM yyyy, HH:mm"; the screen's New bookmark writes the month in the app's language). It is written to the native queue first, then sent; one that cannot be sent waits for the next play, resume or network return. Error `not_playing` when no book is loaded. |
| `setSettings` | `jumpBackSeconds`, `jumpForwardSeconds`, `disableAutoRewind`, `disableFade`, `chapterTrack` | `true` |
| `snapshot` | none | The state map below, or `null` when the service has no book. |

**EventChannel `io.github.aaronified.tippani/listen_state`.** The state map is sent on every change and once a second while playing:

`itemId`, `title`, `author`, `coverUrl`, `playing`, `buffering`, `positionSeconds` (double), `durationSeconds` (double), `chapterIndex` (int, -1 when the book has no chapters), `chapters` (`[{title, start, end}]` in seconds, empty with no chapters), `speed`, `sleepRemainingSeconds` (int or null), `sleepEndOfChapter`, `syncFailed` (two failed syncs in a row), `playMethod` (`direct`, `transcode` or `local`), `error` (null, `unauthorised`, `network`, `server` or `other`) and `bookmarkedNow` (a bookmark exists at the current second).

A refused refresh sets `error` to `unauthorised`; a network failure never does. Clips and transcription are described under "Bookmark clips and transcription" below. Not part of this version: widgets. `downloaded` (bool) is also in the state map: the loaded book is complete on disk.

## Downloads

Offline audio, native (`listen/Download*.kt`, `LocalSessions.kt`). The calls are on the same MethodChannel; the list is a second EventChannel.

| Method | Arguments | Returns |
|---|---|---|
| `download` | `itemId`, `title?`, `author?` | `true`. Queues the book; the native side fetches the expanded item itself. Calling it again for a failed or paused one resumes it from the `.part` length. A book already complete is left alone. |
| `cancelDownload`, `deleteDownload` | `itemId` | `true`. Both remove the files and the record. A book playing from them stops first and is no longer the last book. |
| `downloads` | none | `List<Map>`, the same maps as the stream. |
| `openAppSettings` | none | `true` when Android's page for this app opened (Permissions → Microphone is one tap in), `false` when it would not. |
| `posters` | none | `Map`, item id to the absolute path of a poster already on the phone: every downloaded book, and the book being continued. The one answer the widget, Android Auto, the player and the Continue row all use. |
| `backfillDownloads` | none | `true`. Fetches the poster and details of finished downloads that lack them, then the stream carries them. |
| `uploadLocalSessions` | none | The number sent. Call it when the app opens; the service also does it on start, when the network returns and on the next play. |
| `setSettings` | adds `wifiOnly` (default true), `storageCeilingBytes` (default 5 GB; 0 or less means none), `deleteAfterFinishing` | `true`. Keys left out keep their stored value. |

**EventChannel `io.github.aaronified.tippani/listen_downloads`.** The full list on every change, at most once a second. Each map: `itemId`, `title`, `author`, `state` (`queued`, `downloading`, `done`, `failed`, `paused`), `bytesDone`, `bytesTotal`, `bytesPerSecond` (how fast the download going now is moving, from the last four seconds; 0 when nothing is downloading), `tracks` (file count), `error` (null, `storage`, `network`, `unauthorised`, `wifi` or `other`), `errorDetail` (with `storage`: `ceiling` for the storage limit, `disk` for a full phone, else null) `coverPath` (absolute path or null), and `narrator`, `series`, `description` and `year` (text, empty when unknown). `play` also takes `paused` (bool): the book is loaded and left paused.

Rules: one book at a time; a file is complete only when its length equals the size the server reported; nothing is evicted. `paused` with `wifi` means waiting for an unmetered network and starts by itself when one returns. Only a complete book plays from disk (`playMethod: "local"`, no server session); one still downloading streams. Progress made offline is kept as a local session and sent with `POST /api/session/local`, once by id, deleted when the server answers 200.

## Bookmark clips and transcription

Native (`listen/clips/`, see its README). Pressing Bookmark (the in-app button, Android Auto's action, the notification) writes a row first, then the Audiobookshelf bookmark as before, then keeps a clip of the audio around the press and, later, its words. Dart reads the rows and adds the quote to the phone's library (ADR-0113), from where the push sync sends it; native never uploads to Tippani.

**Row states.** `pending` (row written, no clip yet), `clipped` (an AAC clip is stored), `transcribed` (the text is on the row), `queued` (Dart added the quote to the annotations; the text is kept), `titled` (a `transcribed` row whose ABS title is now the text's first words; it has **not** been added, and Dart reads it as `transcribed`). Only `queued` means added. A row that is `queued` and has had its ABS title sent stays `queued`. A failure never goes back a state or loses the clip: the row keeps its state and `transcribeError`.

| Method | Arguments | Returns |
|---|---|---|
| `bookmarks` | `state?` (one of the five) | `List<Map>`: `uuid`, `itemId`, `bookTitle`, `author`, `isbn?`, `asin?`, `language?`, `positionSeconds` (double), `chapterTitle?`, `createdAt` (ms), `state`, `transcript?`, `hasClip`, `transcribeError?`, `absSynced`, `clipStartSeconds?` and `clipSeconds?` (where the clip lies in the whole book; absent on a row made before the portion screen), `sentences` (`[{text, start, end, speaker?, cutStart, cutEnd, words: [{text, start, end, estimated, speaker?}]}]`, seconds from the clip's start; `estimated` says the word's time was worked out and not measured, `speaker` is an id such as `S1` or null, `words` is empty on a row saved before ADR-0113), `speakerNames` (`{S1: name}`, what the reader called the voices) and `portionStart?` and `portionEnd?` (the portion the reader chose, in book seconds). Error `bad_args` for an unknown state. |
| `setPortion` | `uuid`, `start`, `end` (book seconds, `end` not before `start`), `moved?` | `true`. Keeps the portion on the row. `moved: true` says the Audiobookshelf bookmark now sits at `start` with its title, so the title step does not send one to the press time. Errors `bad_args`, `not_found`. |
| `setSpeakerName` | `uuid`, `speaker` (an id such as `S1`), `name?` | `true`. Keeps the name on the row; an empty name takes it away. Errors `bad_args`, `not_found`. |
| `transcribePending` | none | `{done: int, left: int, refused: null, "battery", "playing", "thermal" or "no_engine"}`. A work's page calls it when it opens with clips waiting for words. It runs on demand (no charger needed) until nothing is left or a gate refuses. The reply comes when the run ends, which can take minutes; it is cancelled, answering `playing`, if playback starts. |
| `transcribeNow` | `uuid` | The same map, for that one row. A `pending` row with no clip (a press the tap missed) gets one sliced from the downloaded book. Error `not_found`. |
| `markQueued` | `uuid` | `true`. Sets `queued` and keeps the transcript. Errors `not_found` and `no_transcript`. |
| `setTranscript` | `uuid`, `texts` (each sentence's new text, the times stay) or `transcript` (the whole clip's; its sentences are dropped) | `true`. Words of nothing but space are no words: `transcript` and `sentences` go, a row not yet `queued` returns to `clipped` or `pending`, and the phone may make them again (ADR-0055). The ABS title is not sent again. Words typed while the clip is being heard are not written over. Errors `bad_args`, `not_found`. |
| `deleteClip` | `uuid` | `true`. Deletes the clip, the transcript **and the row**. The ABS bookmark stays on the server, and a press still waiting in the send queue is still sent. A quote already added from the row stays in the library. |
| `speechAvailability` | none | `"ondevice"`, `"online_only"` or `"none"`: what the phone's speech service will do. `online_only` means only the default recogniser exists, which may send audio to a server, and it is used only when `allowOnlineSpeech` is on. `none` includes Android 12 and older, which cannot take file audio. |
| `speechStatus` | `language?` | `{availability, service, language, modelInstalled}` for the Speech check screen: `availability` as `speechAvailability`; `service` the speech service app's name or null; `language` the BCP-47 tag asked about (English when none given); `modelInstalled` whether the on-device model for it is installed (`checkRecognitionSupport`, Android 13 and newer), null when the phone cannot say or answers within 4 s of nothing. |
| `speechTest` | `route` (`device` or `online`) | `{text, error, seconds}`: the phone's recogniser run on the saved sample `res/raw/speech_check_sample.wav` (a spoken English sentence, about 6 s, made with a text-to-speech voice). `device` uses the on-device recogniser; `online` skips it and uses the phone's default recogniser whatever `allowOnlineSpeech` says (the screen asks first). `error` is a clip-pipeline code (`no_speech`, `language`, `network`, ...). Nothing is logged. |
| `speechModelStorage` | none | `{dir, freeBytes}`: the folder for Tippani's own speech model (`filesDir/speech_models`, made if missing) and the free bytes on that storage. |
| `ownSpeechTest` | `model` | `{text, error, seconds, loadSeconds, audioDecodeSeconds, audioSeconds, peakMb, sentences, starts, words, measuredWords, speakers}`: the saved sample run through `WhisperTranscriber`, the model the `choice` file names. `seconds` is the voice detector plus the model; `starts` holds each sentence's start and end in seconds; `measuredWords` counts the words the model timed itself (0 with a model exported without attention outputs) and `speakers` the voices told apart. `error` is `language`, `model_files`, `model_load`, `decode` or `too_short`. |
| `openVoiceSettings` | none | `true` when the phone's voice input settings (or, failing that, its language settings) opened, `false` when neither would. That is where the speech model for a language is downloaded. |
| `setSettings` | adds `bookmarkWindowBeforeSeconds` (default 90), `bookmarkWindowAfterSeconds` (default 30), both 10 to 180; `allowOnlineSpeech` (default false); `minBatteryPercent` (default 15, never below 10); `monthNames` (the twelve months in the app's language joined by `\|`, for the date a press with no title is named by) | `true`. Keys left out keep their stored value. |

**EventChannel `io.github.aaronified.tippani/listen_bookmarks`.** The full list of the maps above, on listen and on every change of any row.

Rules: the clip is `filesDir/listen/clips/<uuid>.m4a` (AAC, about 32 kbps mono 16 kHz) and is left out of Android's backup, as are the rows. Transcription is a WorkManager job that needs a charger and a battery that is not low, and it also checks before every clip that playback is not active, the battery is at least `minBatteryPercent` (even on a charger) and the phone is not hot; starting playback cancels it, and it is queued again when playback pauses or the app starts. The phone's on-device recogniser is used, with the book's language (English if unknown); Whisper is not built. A phone whose recogniser will not take file audio leaves the clip `clipped` with `transcribeError` (`unsupported`, `permission`, `no_speech`, `language`, `network`, `no_recogniser`, `online_not_allowed`, `timeout`, `decode`, `too_short` or `recogniser_<code>`); `no_audio` means there was no clip to make. Reading the transcript is for the person's own library; nothing logs it.
