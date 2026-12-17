# ADR-0115: The speech models offered are the ones the server lists, and each says what its files give

- **Status:** Accepted. Follows the Tippani server's ADR-0977 (every speech model carries the two voice models, and two more are Whisper exports that measure word times). Extends [ADR-0052](ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md) and [ADR-0112](ADR-0112-A-Bookmarks-Words-Carry-Their-Times-And-Voices-And-Sentences-End-Where-The-Narrator-Stops.md).

## Decision

1. **The server's list is the source of truth.** The speech settings offer every model `GET /models/speech` lists, plus the two English models while the server has not answered, so a phone that is offline still shows what it has. The default stays `whisper-tiny.en-int8`; nothing changes for a reader who never opens the screen. The choice is the `choice` file, as before, and any model id that is a folder name is accepted.
2. **What a model gives is read from the files its folder holds** (`ready.json`), shown as chips on a downloaded model: Speakers when both voice models are there; Word times when the model is a Whisper export with attention outputs, which the server marks by `attention` in the id (nothing in a file's bytes says so cheaply). `SpeechModelFeatures` (Dart) and `ModelCapabilities` (Kotlin) are the same rule.
3. **A model fetched before the voice files were added shows an update.** The phone compares the server's list with its own marker; when files are missing, the row says so and Update fetches only those, with the same resume and SHA-256 check, then rewrites the marker. The model keeps working meanwhile, with sentence times and no speakers.
4. **A multilingual model gets the clip's language.** An English-only (`.en`) model still reads English and refuses another language; a model without `.en` is given the clip's own language code. When the chosen model cannot read a clip's language but another whole one can, that one is used.

## Why

The two ids were written into the app, so the attention models, and any model the server lists later, could not be chosen, and a reader had no way to see that the voice files are what give speakers and measured times.

## Rejected

- **A fixed list with the two new ids added.** The next model the server adds would need another app release.
- **Re-downloading a model to update it.** Most of its bytes are already on the phone and verified.
- **Reading the word-time capability from the model's files.** The attention outputs are inside the decoder; the id is the only cheap and honest signal until the server says it in the list.

## Costs

- A fresh open of the screen with an installed model now asks the server for its list (silently; a server that does not answer is no news, not an issue).
- Whether the attention models really measure word times is the server's ADR-0977 open question; the chip follows the id, not a measurement.
