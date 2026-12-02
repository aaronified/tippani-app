# ADR-0045: A bookmark without words says what to do, and can try online speech once

- **Status:** Accepted. The owner, 30 November 2026: "apparently my phone has not stt model for english. The app shows me that, but doesn't tell me what to do", then, after the check against Fluenough, "Yes."

**Decided.** When a bookmark clip has no words because of the speech recogniser, the Imports card names the cause and offers the fix:

1. **Allow online** appears when the setting is off and the error is `language` or `online_not_allowed`. One tap turns on `ListenPrefs.allowOnlineSpeech` and retries at once.
2. **Open voice settings** opens the phone's voice input settings (`Settings.ACTION_VOICE_INPUT_SETTINGS`, then `ACTION_LOCALE_SETTINGS`), where the offline model for the book's language is downloaded.
3. **Put words to them now** still starts the transcription.
4. **One retry online.** If the on-device recogniser answers `language` and online speech is allowed and an online recogniser exists, the same clip is tried once more through it (`SpeechChoice.retryOnline`). The error wording says what each case needs.

**Why.** Before, the card said only that the language was missing. The switch was in the Bookmarks settings and the model download was on the phone's own screens, so the owner could not act on it.

**Not solved, and why.** The owner's online mode still failed after this. Fluenough works because it listens on the live microphone; Tippani feeds a saved clip to `SpeechRecognizer` as file audio (`EXTRA_AUDIO_SOURCE`, Android 13 and up), and Google's recogniser can answer `no_match` to a piped stream. Tippani cannot fall back to the microphone, since the audio is the book playing. So the lasting fix is a speech model that Tippani ships itself, which is the next piece of work and has its own decision once the mockup ("Bookmark Words") is settled.

**Costs.** The retry adds one more recogniser call for a clip that already failed. The Bengali strings for the new buttons are not reviewed. The Kotlin test for `retryOnline` was added but not run locally (no JDK on the build machine); CI builds the app.
