# listen/clips tests

JVM unit tests for `listen/clips` (run with `gradle -p android :app:testDebugUnitTest`).

- `ClipMathTest.kt`: window clamping and the file-fallback rule; the resampler (pass-through, stereo downmix, 48 kHz and 44.1 kHz down, a slow source held, blocks equal to the whole); the ring (wrap, long write, clear and epoch, the clear hook, media-time lookup, a jump in media time); the heard clock; a capture (complete, early pause, seek, a gap, a window longer than the ring); the recorder (the sink position picks the ring sample, speed, the after window, a seek mid-capture, an empty ring, no media time, cancel); the sink settings that keep float output, offload and tunnelling off; file spans over several tracks; language tags; the title excerpt.
- `BookmarkPipelineTest.kt`: the row store (idempotent by uuid, one second apart shares a row, persists, a damaged store, change notifications, the map Dart reads); the clip settings; the speech choice and engine chain; the runner (every gate, the battery check before every clip, idempotence, a failed clip keeps its clip, cancellation, the title waiting for offline and for the ABS bookmark, queued rows, pending rows with no clip); and "kill after each step", which rebuilds the store and queue from their persisted form after every step and asserts one row and one ABS bookmark throughout.
- `../AbsBookmarkTitleTest.kt`: `updateBookmarkTitle` against a MockWebServer (PATCH; delete then create on 404 or 405; a 500 is not retried that way) and the session metadata parse.

The codecs (`AacClip`, `PcmDecoder`), the audio sink wrapper and the speech recogniser need a device and are not covered here.
- `SpeechCheckTest.kt`: `SpeechCheck.hasModel`, which of the installed on-device models count for a language.
