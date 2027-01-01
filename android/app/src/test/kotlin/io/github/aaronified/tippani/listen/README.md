# listen tests

JVM unit tests for the native player (run with `android\gradlew.bat -p android :app:testDebugUnitTest`).

- `ListenMathTest.kt`: chapter lookup, the previous-within-4-s rule, clamping, auto-rewind, sleep fade, end of chapter, sync rules.
- `AbsNetTest.kt`: against a MockWebServer. Two concurrent 401s cause exactly one refresh; the rotated pair is written before it is returned; a refused refresh is `unauthorised`; a network failure is not; request bodies and the play-session parse.
- `TippaniGatewayTest.kt`: two MockWebServers, one for the Tippani server and one for Audiobookshelf. The path, method and body of every control call through the gateway, with the device token and none of the phone's own; 409, 401, 403, 404 and 5xx mapping; a server that goes down mid-session is `network` only; selection and fallback (no feature, not connected, needs login, offline, status failing, no `setServer`, unreachable); the choice kept and read again; the short-lived token's cache, renewal, one fetch for two refusals and use of an unexpired token when a fetch fails; audio going to Audiobookshelf with that token and one refresh-and-retry on a 401.
- `DownloadManagerTest.kt`: the download loop against a MockWebServer that honours `Range` and a temp folder. Resume from a `.part` with `Range`; complete only at the reported length; a full disk and too little free space stop cleanly; the ceiling refuses; the queue runs one book at a time in order; Wi-Fi only waits on a metered network; delete; restart; the expanded-item parse; the snapshot fields.
- `LocalSessionsTest.kt`: a local session is sent once to `/api/session/local` and removed after a 200, kept after a failure, not sent while it is the one playing, and dropped if nothing was played.
- `DownloadSettingsTest.kt`: the download settings, their merge with stored ones, and the one-a-second throttle.
- `BrowseBudgetTest.kt`: the time budget for a folder (ADR-0084, ADR-0161), in real time with a 150 ms budget: fast and slow answers, the known answer at once, no repeat announcement, the second open, local folders, shared calls, a failing server, a slow failure not retried by the ask it brings, the copy dropped on a failure and on a restart.
- `BrowseTreeTest.kt`: against a MockWebServer. The two tabs and their order, the Library as one sorted list and its rows of 250, the reason rows (sign in, no signal, each server), no book from a copy, a change of network, a 401 refreshing once, search, voice matching and ids.
- `PosterLookupTest.kt`: the poster address of a row, no fetch for an id the tree never listed or for a bad id, a fetch into the cache only, the continued book's poster, a failed fetch and a server that never answers.
- `AbsBookmarkTitleTest.kt`: changing a bookmark's title (PATCH, or delete and create) and the play-session metadata.
- `clips/`: the clip pipeline's tests, see its README.
- `BookmarkQueueTest.kt`: the offline bookmark queue (idempotent by second), the last-book store and the settings.
- `ButtonPlanTest.kt`: the car gets rewind and bookmark in its two slots and the forward jump and speed in the overflow; the phone keeps the two jumps in theirs; every button is placed once; the session-wide layout is the car's; the reader's choice of the two slots is honoured, a swap swaps, and an unknown name or one button twice falls back to the default.
- `BookmarkNameTest.kt`: the date a bookmark with no title is named by, with the months Dart hands over or in English.
- `PosterSizeTest.kt`: the decode sample size, fitting a poster to 512 px with its shape kept and never enlarged, and which book ids are poster addresses.
