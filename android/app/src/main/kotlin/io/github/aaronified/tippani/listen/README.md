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
| `ArtworkProvider.kt` | A read-only content provider that hands Android Auto the playing book's poster as a small JPEG (`content://<app>.artwork/cover/<book id>`), made from the poster the app keeps, at most 512 px on the long side. The chapter items point at it (`ArtworkUris` in `ChapterPlayer.kt`). |
| `PosterSize.kt` | The poster size choice (decode sample size, fit to 512 px) and the book-id check for a poster address, pure and tested. |
| `BrowseNodes.kt` | The tree's plain types: `Node` (a row: folder, book or info line), `BrowseLabels`, `BrowseSettings` (drawdown limit, series order), `BrowseIds`, `pageOf`, and the `DownloadedBooksSource` interface with `DownloadedBooks.source` for the Downloads tab. |
| `BrowseTree.kt` | The Android Auto browse tree, with no Android types. See "The browse tree" below. |
| `BrowseBudget.kt` | The time budget for a folder in Android Auto (ADR-0084): 2.5 seconds for the server, then what is known, with the call kept running and the car told when it ends. No Android types. |
| `BrowseCache.kt` | The last good listings, in memory and in `files/browse/` (one JSON file per listing). |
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

The root has four tabs, in this order: **Continue** (items in progress, most recent first), **Recent** (the "recently added" shelf of each book library, newest first), **Libraries** and **Downloads**. **With no signal (`BrowseTree.online`, from `ConnectivityManager` in `BrowseHost`), or a Tippani server that does not answer, or one that says Audiobookshelf is offline (`GatewayReason`), the root is the Downloads folder itself**, led by an info row saying which of the three it is, then the downloaded books or a "Nothing downloaded" row. Online and reachable, the four tabs. There is no Bookmarks tab. Under Libraries there is one folder per book library (podcast libraries are skipped), and in it Authors, Series, Collections and Discovery.

- **Books.** A book is a playable `MediaItem` whose `mediaId` is the bare library item id. It shows the author as subtitle, the cover (`/api/items/{id}/cover?width=400&format=webp`, no token in the address) and the played share as Android Auto's completion extras. A folder is browsable and not playable. A chapter of the playing book has the id `itemId#n` and is not part of the tree.
- **Long lists.** Authors, series, collections and an author's books are sorted by title. Above the drawdown limit (default 100) they are shown as first-letter folders (`A`, `B`, ..., `#`), each with its count. Continue, Recent, Discovery and a series are never grouped, because their order matters.
- **Series.** Books are in sequence order, ascending by default, titled "N. Title" (`1.5. Title` for a half step). The sequence is read from `seriesSequence`, the series entry of the metadata, or the "#3" after the series name; a book with no sequence goes last. Both settings (`auto.drawdownLimit`, `auto.seriesAscending`) are read from the native store with the official app's defaults; nothing in Dart sets them yet.
- **Paging.** `onGetChildren` pages one listing. The listing is held for 30 seconds, so the pages of one browse make one request.
- **Search.** `onSearch` and `onGetSearchResult` search each book library (titles first, then series, 20 each) and ignore authors. A voice request arrives as a `MediaItem` with a search query and no id; the first title containing the query plays, else the first result, and a blank query plays the most recent book in progress.
- **Playing.** A tapped or spoken book goes through `ListenEngine.play`, so it starts at the server's position. With no network the last book still resumes from local data. Browsing never plays: nothing starts until a controller sets a book. Media3 binds the service for a browser without making it a foreground service; the service goes foreground by itself when audio starts, and this code does not change that.
- **No Flutter, locked phone.** Everything reads the active account through `ListenStore.account` and goes to Audiobookshelf through `AbsNet` and the server's gateway. With no account, or when the server's connection is refused, the root is a single row, "Sign in on your phone".
- **Offline.** Each listing that loads is kept in memory and on disk, keyed by account, server and listing. When the server cannot be reached the last copy answers, and its age is not shown. With no copy the answer is one info row ("Can't reach Audiobookshelf", with the hint "Check the phone's connection"), never an error. A "recent" root request (`LibraryParams.isRecent`) answers the last book from local data.
- **Downloads.** The tab lists `DownloadedBooks.source.books()`, empty until the download manager registers a source. Ids must be library item ids, so a tap plays through the same path.

Strings are `listen_tab_*`, `listen_authors` and the like in `res/values` and `res/values-bn`. Routes used: `/api/libraries`, `/api/libraries/{id}/items`, `/series`, `/authors`, `/collections`, `/personalized`, `/search`, `/api/collections/{id}`, `/api/me`, `/api/me/items-in-progress` and `/api/items/{id}`.

Nothing here logs a token, a password or a header. Not built yet: the PCM tap, clips and Whisper.

## Widgets

The home-screen widgets (now playing strip, and a 4x2 bookmark widget) live in `widget/`; see its README. They draw from the engine's snapshot or the native store, and their buttons reach the engine through `ListenHub`. `ListenService` calls `WidgetUpdater.onSnapshot` from the emitter and `WidgetUpdater.refresh` from `onDestroy`; nothing else in this folder knows about them.
