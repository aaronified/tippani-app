# lib/listen/player

The Dart side of the native player. The player itself is a Kotlin service (`android/.../listen/`), because it has to run with the app closed and with no Flutter engine, which is what Android Auto needs. The files here only mirror its state and send it commands; the contract is in `../README.md`.

- `listen_backend.dart`: `ListenBackend`, the line to the service (a method channel for calls, an event channel for snapshots). Tests use `test/support/fake_listen.dart` instead.
- `player_state.dart`: `PlayerState`, one snapshot, replaced whole on every change. `positionAt` moves the position on between the once-a-second reports so a bar is smooth.
- `listen_controller.dart`: `ListenController`, what the screens use. Every button is one call.
- `listen_prefs.dart`: the player's settings (jump amounts, which bars, scaling by speed, auto rewind, fade), kept for the account in use and sent to the native side whenever they change. Defaults are the Audiobookshelf app's.
- `listen_controller.dart` also carries `speechStatus`, `speechTest`, `speechModelStorage` and `ownSpeechTest` for the Speech check screen; `listen_prefs.dart` keeps the last result of each speech route (`speechResults`, `setSpeechResult`).
- `download_state.dart`: `DownloadItem`, the native side's list of books kept for offline listening (stage, bytes, problem, cover).
- `bookmark_clip.dart`: `BookmarkClip`, an audiobook bookmark as the native side keeps it (moment, chapter, stage from pending to titled, clip, words), and `TranscribeOutcome`.
- `bookmark_pipeline.dart`: the step Dart owns. When the reader adds a clip, its words become one quote on its book in the phone's library, tagged `bookmark` and holding its audio time (ADR-0113); the ordinary push sync sends it to the server, and nothing goes to Pending imports. Then the native side is told the row is added (`queued`). A quote already written for a row (the app stopped before the row was marked) is found by its book and the time of the press, and no second one is made.
- `bookmark_moves.dart`: `BookmarkMoveQueue` and `PendingMove`, an Audiobookshelf bookmark move that did not finish (item, from, to, title, whether the new bookmark is made). `BookmarkPipeline.retryMoves` tries them again, new bookmark first and old one deleted after, quietly, from the sync's after-list when the network returns (ADR-0057).
- `play_from_here.dart`: `playFromHere`, which starts the book of a quote's `QuoteAudio` at its start through `ListenController.play`, and says why not (`PlayFromHereResult`: not connected, gone, unreachable) unless the book is kept on the phone.
