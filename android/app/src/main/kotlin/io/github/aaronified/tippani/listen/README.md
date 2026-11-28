# listen (native)

The native half of audiobook playback. It plays with no Flutter engine running, which is what Android Auto and the headset buttons need. The Dart half is `lib/listen/`; the plan is the wiki's `Plan-Listen`.

| File | What it holds |
|---|---|
| `ListenMath.kt` | The pure maths, with no Android types so a JVM test covers it: chapter lookup, the "previous within 4 s" rule, clamping a chapter-relative seek, auto-rewind steps, the sleep-timer fade and end-of-chapter target, sync intervals, progress text. |
| `AbsNet.kt` | The native Audiobookshelf client (play session, sync, close, bookmarks). It is the only place that refreshes tokens: one refresh at a time behind a mutex, the rotated pair written to the vault before it is used, one refresh and one retry on a 401. A refused refresh is `unauthorised`; a network failure is never a sign-out. It also builds the OkHttp client ExoPlayer streams with, which adds `Authorization: Bearer` to every request to the server and never puts a token in an address. |
| `ListenStore.kt` | The small native store (SharedPreferences): active account, settings, the last book with its chapters and files (so the service can resume with no network), and the queue of bookmarks that could not be sent yet. |
| `ChapterPlayer.kt` | A Media3 `SimpleBasePlayer` around the real ExoPlayer. The session sees one chapter at a time, so the car's seek bar is chapter-wise. `PlayableBook` holds a book's chapters and file offsets. |
| `ListenEngine.kt` | Loads a book, owns the ExoPlayer, keeps ABS informed (sync every 15 s, 60 s on a metered network), applies auto-rewind, the sleep timer and the speed, queues and sends bookmarks, and builds the state snapshot Dart reads. |
| `ListenService.kt` | The `MediaLibraryService`: media session, notification, custom actions (jump back, jump forward, speed, bookmark), headset buttons, resumption and the browse root with one "Continue" folder. |
| `ListenGraph.kt` | The process-wide store and one `AbsNet`, so the service and the channel share one refresh mutex. |
| `ListenChannel.kt` | The Flutter channels and `ListenHub`, which starts the service when a call arrives with none running. The contract is in `lib/listen/README.md`, "The native player". |
| `DownloadModels.kt` | A download's records (`DlRecord`, `DlTrack`), `DownloadPlan.parse` (reads `GET /api/items/{id}?expanded=1`) and `DownloadStore`, which keeps them in the same SharedPreferences as the rest. |
| `DownloadManager.kt` | The transfer loop: one book at a time into `filesDir/listen/abs/<itemId>/<index>.<ext>`, each file as `.part` until its length equals the reported size, resumed with `Range`, never evicted. Honours Wi-Fi only, the storage ceiling and a full disk. It knows nothing of Android: the HTTP transport, the disk and the network state are interfaces, so the tests drive it with a MockWebServer and a temp folder. |
| `DownloadJobService.kt` | `DownloadJobs.schedule` and the `JobService` that runs the queue. On Android 14 and later it is a user-initiated data transfer job with its notification, not a foreground service; if the system refuses that (the app is not visible), an ordinary job with the same network rule. |
| `DownloadGraph.kt` | The one `DownloadManager` and `LocalSessions` for the process, and `SendThrottle` (at most one list a second). |
| `DownloadChannel.kt` | The download methods on the player's MethodChannel and the `listen_downloads` EventChannel. |
| `LocalSessions.kt` | The sessions made while playing downloaded files: kept on the phone, sent with `POST /api/session/local` on events only, once each by id, deleted when ABS answers 200. |

A book that is complete on disk plays from its files (`playMethod: "local"`) with no server session; `ListenEngine` writes its progress to the native store and to a local session. Only a complete book plays locally; a download in progress streams.

Strings for the notification and Android Auto are in `res/values/strings.xml` and `res/values-bn/strings.xml`. The unit tests are in `android/app/src/test/kotlin/.../listen/`.

Nothing here logs a token, a password or a header. Not built yet: the rolling buffer, the PCM tap, clips, Whisper, widgets and the four-tab Android Auto tree.
