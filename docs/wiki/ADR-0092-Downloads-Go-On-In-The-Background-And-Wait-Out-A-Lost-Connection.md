# ADR-0092: Downloads go on in the background and wait out a lost connection

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built for update, book file and speech model downloads. The owner, 11 December 2026: *"I need to have the app in the forefront for updates to be downloaded. It should be able to download in the background. Not just updates, everything. And if connection is lost, it should periodically reconnect and only fail once it sees no respite."* The audiobook download already ran as a user-initiated job and keeps its own rules.

**What was decided.**

1. **A foreground service that does no work.** `TransferService` (type `dataSync`, permission `FOREGROUND_SERVICE_DATA_SYNC`) only tells Android a file is moving, with one low-priority notification, so the process is not stopped when the app leaves the screen. `lib/harness/transfers.dart` starts it when the first download begins and stops it when the last ends, however many are running. The downloading stays in Dart, where it can be tested.
2. **A lost connection is waited out.** `withRespite` retries a transient failure (no connection, a timeout, a 5xx, 408 or 429, a stream cut short) after 3 s, doubling to 30 s, and fails only when 10 minutes pass with no bytes received; every chunk restarts that clock. A refusal (403, 404) fails at once.
3. **Resume, not restart.** A book file keeps its `.part` across attempts and asks for `Range: bytes=<kept>-`; a server that answers 200 instead starts the file over. The speech model download already resumed and now retries the same way. The update uses `ota_update`'s own download, kept alive by the service; its stall watchdog still ends a transfer that moves nothing.

**Rejected.** WorkManager with a native downloader for every kind of file: a second implementation of the transfer loop in Kotlin, which cannot be tested without a phone, beside the Dart one that can.

**Not verified.** No real phone has run the service; Android 14 and later may refuse a foreground start from the background, in which case the download runs while the app is in front, as before.
