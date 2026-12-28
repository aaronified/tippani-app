# listen (native)

The native half of audiobook playback. It plays with no Flutter engine running, which is what Android Auto and the headset buttons need. The Dart half is `lib/listen/`; the plan is the wiki's `Plan-Listen`.

| File | What it holds |
|---|---|
| `ListenMath.kt` | The pure maths, with no Android types so a JVM test covers it: chapter lookup, the "previous within 4 s" rule, clamping a chapter-relative seek, auto-rewind steps, the sleep-timer fade and end-of-chapter target, sync intervals, progress text. |
| `AbsNet.kt` | The native Audiobookshelf client (play session, sync, close, bookmarks). Its direct path (the phone's own tokens, with a refresh behind a mutex) is dead since ADR-0059: the connection store `ListenGraph` gives it is always empty, so every call goes through the gateway. The dead code is still to be cut out. It also builds the OkHttp client ExoPlayer streams with, which adds `Authorization: Bearer` to every request to the server and never puts a token in an address. |
| `TippaniGateway.kt` | The client for the Tippani server's Audiobookshelf gateway (ADR-0056): sends control calls to `/api/integrations/abs/api/...` with the device token (read from `../TippaniServer.kt`), maps the server's `{error}` and 409 onto `AbsError`, decides whether the gateway is usable (the `abs-gateway` feature, connected, not `needs_login`, not offline; kept 60 s), and keeps the short-lived Audiobookshelf token for audio and downloads in memory. `AbsNet` uses it when it is usable and the direct path otherwise. |
| `ListenStore.kt` | The small native store (SharedPreferences): active account, settings, the last book with its chapters and files (so the service can resume with no network), whether the reader closed the player (`closed`, ADR-0081: the last book is kept but not brought back by itself), and the queue of bookmarks that could not be sent yet. |
| `ChapterPlayer.kt` | A Media3 `SimpleBasePlayer` around the real ExoPlayer. The session sees one chapter at a time, so the car's seek bar is chapter-wise. `PlayableBook` holds a book's chapters and file offsets. |
| `ListenEngine.kt` | Loads a book, owns the ExoPlayer, keeps ABS informed (sync every 15 s, 60 s on a metered network), applies auto-rewind, the sleep timer and the speed, queues and sends bookmarks, and builds the state snapshot Dart reads. |
| `ListenService.kt` | The `MediaLibraryService`: media session, notification, custom actions (jump back, jump forward, speed, bookmark), headset buttons and resumption. Browsing, search and tapped or spoken books are handed to `BrowseHost`. |
| `ButtonPlan.kt` | Where the four custom buttons go (pure, tested): the car layout (rewind and bookmark in the two slots of Android Auto's small player, the forward jump and the speed in the overflow) and the phone layout (the two jumps in their slots). The session carries the car layout, because Media3 hands Android Auto only the session-wide set (ADR-0080). |
| `JumpIcons.kt` | Which picture a jump button wears: a ring with the jump length inside, one for each length the settings offer (5, 10, 15, 30, 60, 120 and 300 seconds), for the notification and Android Auto and for the widget, and the ring with no number for any other length (ADR-0083). Pure and tested; a test reads `ListenPrefs.jumpChoices` so the lists cannot drift. |
| `PhoneLayoutNotificationProvider.kt` | Wraps Media3's notification provider so the phone's notification is built from the phone layout while the session carries the car's. |
| `ArtworkProvider.kt` | A read-only content provider that hands Android Auto a book's poster as a small JPEG (`content://<app>.artwork/cover/<book id>`), at most 512 px on the long side. The chapter items (`ArtworkUris` in `ChapterPlayer.kt`) and the browse tree's book rows point at it. |
| `PosterLookup.kt` | Where that poster comes from: the one the phone keeps, its small copy, or, for a book the tree has listed (`ListedBooks`), a fetch with a time limit that writes only to the cache folder. No Android types. |
| `PosterSize.kt` | The poster size choice (decode sample size, fit to 512 px) and the book-id check for a poster address, pure and tested. |
| `BrowseNodes.kt` | The tree's plain types: `Node` (a row: folder, book or info line), `BrowseLabels`, `BrowseIds`, `pageOf`, and the `DownloadedBooksSource` interface with `DownloadedBooks.source` for the Downloads tab. |
| `BrowseTree.kt` | The Android Auto browse tree, with no Android types. See "The browse tree" below. |
| `BrowseBudget.kt` | The time budget for a folder in Android Auto (ADR-0084): 2.5 seconds for the server, then what is known, with the call kept running and the car told when it ends. No Android types. |
| `BrowseCache.kt` | The last good listings, in memory and in `files/browse/` (one JSON file per listing). The Library is never written there. |
| `BrowseHost.kt` | The service side: answers Media3's browse and search callbacks from `BrowseTree`, maps a `Node` to a `MediaItem` (cover, author, played bar), and starts a tapped or spoken book through `ListenEngine.play`. |
| `ListenGraph.kt` | The process-wide store, one `TippaniGateway` and one `AbsNet`, so the service and the channel share one refresh mutex. |
| `ListenChannel.kt` | The Flutter channels and `ListenHub`, which starts the service when a call arrives with none running. The contract is in `lib/listen/README.md`, "The native player". |
| `DownloadModels.kt` | A download's records (`DlRecord`, `DlTrack`), `DownloadPlan.parse` (reads `GET /api/items/{id}?expanded=1`) and `DownloadStore`, which keeps them in the same SharedPreferences as the rest. |
| `DownloadManager.kt` | The transfer loop: one book at a time into `filesDir/listen/abs/<itemId>/<index>.<ext>`, each file as `.part` until its length equals the reported size, resumed with `Range`, never evicted. Honours Wi-Fi only, the storage ceiling and a full disk. It knows nothing of Android: the HTTP transport, the disk and the network state are interfaces, so the tests drive it with a MockWebServer and a temp folder. |
| `DownloadJobService.kt` | `DownloadJobs.schedule` and the `JobService` that runs the queue. On Android 14 and later it is a user-initiated data transfer job with its notification, not a foreground service; if the system refuses that (the app is not visible), an ordinary job with the same network rule. |
| `DownloadGraph.kt` | The one `DownloadManager` and `LocalSessions` for the process, and `SendThrottle` (at most one list a second). |
| `DownloadChannel.kt` | The download methods on the player's MethodChannel and the `listen_downloads` EventChannel. |
| `LocalSessions.kt` | The sessions made while playing downloaded files: kept on the phone, sent with `POST /api/session/local` on events only, once each by id, deleted when ABS answers 200. |

A book that is complete on disk plays from its files (`playMethod: "local"`) with no server session; `ListenEngine` writes its progress to the native store and to a local session. Only a complete book plays locally; a download in progress streams.

Strings for the notification and Android Auto are in `res/values/strings.xml` and `res/values-bn/strings.xml`. The unit tests are in `android/app/src/test/kotlin/.../listen/`.

`clips/` holds the bookmark clips, the PCM tap and the transcription pipeline (see its README). The engine builds ExoPlayer with `TapRenderersFactory`, writes a bookmark row before anything else on a press, and feeds the recorder from its half-second ticker.

Nothing here logs a token, a password or a header. Not built yet: Whisper and widgets.
Nothing here logs a token, a password or a header. Not built yet: the rolling buffer, the PCM tap, clips and Whisper.
## The browse tree

The root has two tabs, in this order: **Downloads** (first, so it is what opens) and **Library** (ADR-0161). The root is the same online or off. A search and a voice request are answered besides the tabs.

- **Books.** A book is a playable `MediaItem` whose `mediaId` is the bare library item id. It shows the title, the author as subtitle, the poster (below) and the played share as Android Auto's completion extras. A chapter of the playing book has the id `itemId#n` and is not part of the tree.
- **Downloads.** The tab lists `DownloadedBooks.source.books()` from the phone alone, with no request and no sign-in check.
- **Library.** Every book of every book library (podcast libraries are skipped) in one list, sorted by title, with no folders. While the server is being asked the one row says "Connecting…"; a list that cannot be had is one row saying why: no signal, Tippani unreachable, Audiobookshelf unreachable, or sign in on your phone. Books are never shown from a copy on disk or after a failed call. A list opened before in this run is shown again at once and checked behind it, unless the phone has no signal. When the default network comes or goes, `BrowseHost` drops what it learned and tells the car, which asks again.
- **Long lists.** Media3 cuts an answer to the car at 256 KB, so the list holds 250 books (`BrowseTree.PART`) and then rows at its foot, "Books 251 to 500" and so on, each a folder of the next 250 in the same order.
- **Posters.** A book row's artwork is `content://<app>.artwork/cover/<id>`. `ArtworkProvider` serves the poster the phone keeps, else its small copy in `cacheDir/artwork`, else, for an id the tree has listed (`ListedBooks`), fetches the cover (8 s) into that folder.
- **Paging.** `onGetChildren` pages one listing. The listing is held for 30 seconds, so the pages of one browse make one request.
- **Search.** `onSearch` and `onGetSearchResult` search each book library's titles (20 each). A voice request arrives as a `MediaItem` with a search query and no id; the first title containing the query plays, else the first result, and a blank query ("play my audiobook") plays the most recent book in progress, from its last copy when the phone has no signal.
- **Playing.** A tapped or spoken book goes through `ListenEngine.play`, so it starts at the server's position. With no network the last book still resumes from local data. Browsing never plays: nothing starts until a controller sets a book. A "recent" root request (`LibraryParams.isRecent`) answers the last book from local data. Media3 binds the service for a browser without making it a foreground service; the service goes foreground by itself when audio starts, and this code does not change that.
- **No Flutter, locked phone.** Everything reads the active account through `ListenStore.account` and goes to Audiobookshelf through `AbsNet` and the server's gateway.

Strings are `listen_*` in `res/values` and `res/values-bn`. Routes used: `/api/libraries`, `/api/libraries/{id}/items`, `/api/libraries/{id}/search`, `/api/me`, `/api/me/items-in-progress`, `/api/items/{id}` and `/api/items/{id}/cover`.

Nothing here logs a token, a password or a header. Not built yet: the PCM tap, clips and Whisper.

## Widgets

The home-screen widgets (now playing strip, and a 4x2 bookmark widget) live in `widget/`; see its README. They draw from the engine's snapshot or the native store, and their buttons reach the engine through `ListenHub`. `ListenService` calls `WidgetUpdater.onSnapshot` from the emitter and `WidgetUpdater.refresh` from `onDestroy`; nothing else in this folder knows about them.
