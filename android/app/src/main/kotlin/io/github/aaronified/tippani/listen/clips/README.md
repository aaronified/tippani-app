# listen/clips (native)

Bookmark clips and their transcription: the phone side of the wiki's `Plan-Listen`, sections "The bookmark pipeline", "Capturing the audio: the PCM tap" and "Whisper on the phone". The Dart contract is in `lib/listen/README.md`, "Bookmark clips and transcription".

```
pending -> clipped -> transcribed -> queued (Dart) -> titled (ABS)
```

| File | What it holds |
|---|---|
| `ClipMath.kt` | The pure parts, with no Android types, so JVM tests cover them: `WindowMath` (window clamp 10 to 180 s, clip start and end, the file fallback rule), `PcmResampler` (any rate and channel count to mono 16 kHz), `PcmRing` (the int16 ring of 180 s with media-time anchors, `clear()` on a seek), `HeardClock` (the sink's position brought forward to now), `ClipCapture` (copies the window out of the ring as it arrives), `TrackRanges` (a book window split over its files), `LanguageTag`, `TitleExcerpt`. |
| `PcmTap.kt` | The Media3 `AudioProcessor` that passes audio through and copies it, as mono 16 kHz, into the ring. `TapRenderersFactory` installs it by overriding `DefaultRenderersFactory.buildAudioSink` with `DefaultAudioSink.Builder.setAudioProcessors`; custom processors run after the 16-bit conversion and before silence skipping and Sonic, so it hears the book at 1x. 16-bit PCM only (anything else throws `UnhandledAudioFormatException`). Float output, offload and tunnelling stay off (`TapSinkSettings`), because any of them bypasses the chain. A small `ForwardingAudioSink` hands the tap the media time of each buffer and learns the playback position. |
| `ClipRecorder.kt` | Starts a capture at a press, maps it to a ring position from the buffers' media time and the sink's reported position (never the wall clock alone), keeps capturing for the after window, and finishes on a pause, a seek or a stop. |
| `BookmarkStore.kt` | `BookmarkRow` and `BookmarkStore` (rows as JSON in the `listen_bookmarks` preferences file, the whole list rewritten on every change), `ItemMetaStore` (isbn, asin, language per book), `BookmarkFlusher` (sends the ABS queue and marks rows synced). |
| `AudioCodec.kt` | `AacClip.encode` (AAC-LC in M4A, 32 kbps mono 16 kHz, `MediaCodec` and `MediaMuxer`, written as `.part` then renamed) and `PcmDecoder` (`MediaExtractor` and `MediaCodec` to 16 kHz mono, whole file or a time range). Needs a device, so no JVM test. |
| `Transcription.kt` | The `Transcriber` interface, `WhisperTranscriber` (a stub that says it is unavailable), `TranscriberChain`, `SpeechAvailability`, the gates (`Gates`, `GateRules`, `Refusal`) and `TranscriptionRunner`, which moves rows forward one clip at a time with every gate checked before each. |
| `PhoneSpeech.kt` | `speechAvailable(context)` and `PhoneSpeechTranscriber`: the system `SpeechRecognizer` fed the clip through a pipe (`EXTRA_AUDIO_SOURCE`, Android 13 and newer). |
| `SpeechCheck.kt` | What the Speech check screen asks: the speech service's name, whether the on-device model for a language is installed (`checkRecognitionSupport`), and `test`, which runs the saved sample (`res/raw/speech_check_sample.wav`) through `PhoneSpeechTranscriber` on the on-device route or, with `forceOnline`, the default recogniser. `hasModel` is pure and has a JVM test. |
| `ClipGraph.kt` | The process-wide wiring: `ClipGraph`, `AndroidGates` (battery, playback flag, thermal), `ClipFinisher` (capture to clip file), `BookmarkHub` (the EventChannel sink), `TranscriptionJobs` and `TranscribeWorker` (WorkManager), `TranscriptionHub` (foreground runs, cancelled when playback starts). |
| `ClipChannel.kt` | The channel methods and the `listen_bookmarks` EventChannel. |

## Rules

- **The row is written first.** A press writes the row, then queues the ABS bookmark, then starts the clip. Two presses less than a second apart on one book share a row; further apart they are separate rows. Every later step is idempotent by uuid and only moves a row forward.
- **Clips** are `filesDir/listen/clips/<uuid>.m4a`. They are excluded from Android's backup with the bookmark rows (`res/xml/backup_rules.xml`, `data_extraction_rules.xml`). A clip is never deleted by a failure; a failed transcription leaves the row `clipped` with `transcribeError`.
- **Window:** 90 s before and 30 s after by default (`bookmarkWindowBeforeSeconds` and `bookmarkWindowAfterSeconds`, 10 to 180). The capture copies samples out of the ring as they arrive, so before plus after may exceed the ring's 180 s.
- **File fallback.** When the ring holds clearly less lead-in than wanted (just after a seek) and the book is downloaded, the clip is sliced from the downloaded files instead. A row pressed on a streamed book with nothing in the ring stays `pending` and is marked `no_audio` when a run cannot make a clip.
- **Transcription gates**, checked before every clip: not while a book plays (starting playback cancels the run and the queued job), battery at least `minBatteryPercent` (15, never below 10) even on a charger, thermal status below severe, and an engine that may run. The WorkManager job also requires charging and a battery that is not low. The Pending imports screen runs the same runner on demand with `transcribePending`.
- **Speech engine.** The phone's on-device recogniser first. The phone's default recogniser is used only when there is no on-device one and `allowOnlineSpeech` is on, or when the on-device one has no model for the language (`SpeechChoice.retryOnline`) and `allowOnlineSpeech` is on. Whisper is not built.
- **ABS title.** After transcription the bookmark's title becomes the first words of the text, with `PATCH /api/me/item/{id}/bookmark`; a server that answers 404 or 405 gets a delete and a create at the same time key. It is sent only once the ABS bookmark exists, and a repeat is harmless.
- **Deleting a clip** removes the row, the clip and the words. The ABS bookmark stays.
- Nothing here logs a transcript, a clip path, a token or a header. Counts and uuids only.
