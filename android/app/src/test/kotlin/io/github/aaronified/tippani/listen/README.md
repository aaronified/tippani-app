# listen tests

JVM unit tests for the native player (run with `android\gradlew.bat -p android :app:testDebugUnitTest`).

- `ListenMathTest.kt`: chapter lookup, the previous-within-4-s rule, clamping, auto-rewind, sleep fade, end of chapter, sync rules.
- `AbsNetTest.kt`: against a MockWebServer. Two concurrent 401s cause exactly one refresh; the rotated pair is written before it is returned; a refused refresh is `unauthorised`; a network failure is not; request bodies and the play-session parse.
- `DownloadManagerTest.kt`: the download loop against a MockWebServer that honours `Range` and a temp folder. Resume from a `.part` with `Range`; complete only at the reported length; a full disk and too little free space stop cleanly; the ceiling refuses; the queue runs one book at a time in order; Wi-Fi only waits on a metered network; delete; restart; the expanded-item parse; the snapshot fields.
- `LocalSessionsTest.kt`: a local session is sent once to `/api/session/local` and removed after a 200, kept after a failure, not sent while it is the one playing, and dropped if nothing was played.
- `DownloadSettingsTest.kt`: the download settings, their merge with stored ones, and the one-a-second throttle.
- `BookmarkQueueTest.kt`: the offline bookmark queue (idempotent by second), the last-book store and the settings.
