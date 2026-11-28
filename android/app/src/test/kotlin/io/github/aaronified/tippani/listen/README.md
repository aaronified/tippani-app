# listen tests

JVM unit tests for the native player (run with `android\gradlew.bat -p android :app:testDebugUnitTest`).

- `ListenMathTest.kt`: chapter lookup, the previous-within-4-s rule, clamping, auto-rewind, sleep fade, end of chapter, sync rules.
- `AbsNetTest.kt`: against a MockWebServer. Two concurrent 401s cause exactly one refresh; the rotated pair is written before it is returned; a refused refresh is `unauthorised`; a network failure is not; request bodies and the play-session parse.
- `BrowseTreeTest.kt`: against a MockWebServer. The four tabs and their order, the sign-in row with no account, letter grouping at 100 and 101, series order and "N. Title", paging, the offline fallback (memory and disk), the info row when there is no copy, a 401 refreshing once, search, voice matching and ids.
- `BookmarkQueueTest.kt`: the offline bookmark queue (idempotent by second), the last-book store and the settings.
