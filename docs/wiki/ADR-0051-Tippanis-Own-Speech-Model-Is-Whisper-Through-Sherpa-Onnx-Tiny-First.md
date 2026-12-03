# ADR-0051: Tippani's own speech model is Whisper through sherpa-onnx, tiny.en first

- **Status:** Accepted. The owner, 3 December 2026, asked which model the build should start with and chose "tiny.en, with base.en as an optional bigger download", after a trial on the emulator.

**Decided.**

1. **Engine.** sherpa-onnx (Apache-2.0, bundles onnxruntime, MIT) running OpenAI Whisper English models, int8. Both models are Apache-2.0 per the Whisper model card, and the Silero VAD model is MIT; all fit [ADR-0002](ADR-0002-Licence-Is-GPL-3.0-And-Nothing-Proprietary.md). The licence of the `tiny.en` card was not checked separately and must be before release.
2. **Model.** `tiny.en` int8 (about 104 MB) is the default. `base.en` int8 (about 161 MB) is an optional bigger download from the Speech check screen. Which one becomes the default is decided after both are measured on the owner's phone.
3. **Voice-activity detection is part of it.** Whisper reads only the first 30 s of a clip and writes tags such as `[BLANK_AUDIO]` or `(music)` for silence and noise. Silero VAD chunks the clip (at most 28 s) and removed all non-speech output in the trial. Text that is only a bracket tag is dropped.
4. **Sentence times come from the VAD, not the model.** In sherpa-onnx 2.0.3 the stock int8 Whisper files returned no segment or word times. The VAD segment starts matched the true sentence starts within about 0.2 s on the trial clips. The VAD splits at commas and pauses (20 fragments for 10 sentences), so the app groups fragments into sentences by terminal punctuation. There are no word times. This corrects [ADR-0049](ADR-0049-A-Bookmark-Clip-Gets-Words-Time-And-Chapter-From-The-Selected-Portion.md), which assumed the model gives sentence times.
5. **Delivery.** The model files are a download, never in git or the APK, with a sha256 check and resume. The owner has seen the Speech check mockup with the model served by their Tippani server and said "Build"; the server route and where the files come from are their own change and ADR. The library adds about 28 MB per CPU type, so release builds include arm64 only.

**Trial result (emulator, x86_64, 4 threads, clean text-to-speech clips).** `tiny.en`: 0.06 to 0.10 s of decoding per second of audio, 7.8% word errors on a 62 s clip, 320 to 390 MB peak memory. `base.en`: 0.10 to 0.13, 5.2%, 430 to 560 MB. The trial code is on the branch `trial/whisper-sherpa` and is not to be merged.

**Costs and risks.**

- **Not measured:** speed, battery, heat and memory on a real phone, and accuracy on real human narration with breaths and music. The clips were Windows text-to-speech, so accuracy and VAD cuts are optimistic. Memory of 0.3 to 0.55 GB is heavy on a low-RAM phone.
- Both models mishear some names ("Mr Bennett").
- sherpa-onnx's native and JNI code needs ProGuard keep rules.
- Third-party notices for sherpa-onnx, onnxruntime and the Whisper weights must be added to the app's licences before release.

**Rejected.** Streaming Zipformer (word times, but weaker accuracy) and Moonshine (no times, and some models are not free software) for the first build. `base.en` only (heaviest, no lighter option). Waiting for a real-phone trial before building: the build is behind a download and can be measured on the phone as it lands.
