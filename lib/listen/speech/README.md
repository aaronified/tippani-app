# lib/listen/speech

What the Speech check screen ([ADR-0050](../../../docs/wiki/ADR-0050-The-Speech-Check-Screen-Tests-Each-Route-With-A-Saved-Sample.md)) knows about putting words to a bookmark clip. The screen is `lib/screens/listen/speech_check_screen.dart`; the native half is `SpeechCheck.kt` in `android/.../listen/clips/`.

- `speech_check.dart`: `SpeechRoute` (own model, phone, online), `SpeechCheckResult` (one test's outcome, written to and read from JSON so the last result is kept), `PhoneSpeechStatus` and `SpeechTestOutcome` (the native replies), `speechWillUse` (the rule for the "Will use" line: own model, then the phone's own service, then online only while allowed; a route counts only when its last test heard words) and `speechLanguageName`.
- `speech_model_engine.dart`: `SpeechModelEngine`, the shape of Tippani's own model (a state, and `test()` giving words, seconds and sentence count), and `UnavailableSpeechModelEngine`, the stub this version uses. There is no model, no download and no engine yet; they arrive in later changes.

Tests: `test/screens/speech_check_test.dart`.
