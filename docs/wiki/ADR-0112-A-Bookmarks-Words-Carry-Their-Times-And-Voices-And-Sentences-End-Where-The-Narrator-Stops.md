# ADR-0112: A bookmark's words carry their times and voices, and sentences end where the narrator stops

- **Status:** Accepted. The owner, 16 December 2026, from their phone: every word of a transcript needs a start and an end and who says it, and sentences were being cut where nobody paused ("the American system of jurisprudence." / "or affect our objectivity." / "sometimes even without our knowing it." out of one sentence). Later the same day: the engine cannot name a speaker, so the reader names them. Refines [ADR-0051](ADR-0051-Tippanis-Own-Speech-Model-Is-Whisper-Through-Sherpa-Onnx-Tiny-First.md) (point 4, sentence times from the voice detector) and [ADR-0052](ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md) (point 5, the native transcriber).

## What was wrong

The voice detector cut the clip at every pause of 0.4 s, a breath or a comma, and Whisper read each piece alone. Whisper ends whatever it is given with a full stop and starts it with a capital, so each piece came back looking like a sentence, and the grouper, which ended a sentence at a full stop, believed it. The cut was the detector's and the full stop was the model's answer to the cut; neither was the narrator's. The phone's speech service was asked for no punctuation at all and its segments were joined with spaces, which is the "others and it must be said Some scientists" kind of text. A clip that began in the middle of a sentence said nothing about it.

## What each engine can give

| Engine | Words | Word times | Speakers |
|---|---|---|---|
| Tippani's own model (Whisper through sherpa-onnx 2.0.3) | yes, with punctuation | **Measured**, when the model file was exported with its attention outputs (`enableTokenTimestamps`; sherpa-onnx's `export-onnx-with-attention.py`). A model exported without gives none, and the library says so in its log and carries on. | **Yes, with two more model files**: sherpa-onnx's speaker diarisation needs a speaker segmentation model (pyannote) and a speaker embedding model. Whisper itself tells no voices apart. |
| The phone's speech service, on the phone or online | yes; punctuation only where the service honours `EXTRA_ENABLE_FORMATTING` | none through the file-audio route used here | none |

## Decision

1. **A word is kept with its start, its end, whether the time was measured, and its speaker.** A sentence keeps its words, its speaker (the voice that says most of it) and whether the clip cut into it (`cutStart`, `cutEnd`). The row keeps the names the reader gives the voices (`speakerNames`, speaker id to name). Speakers are anonymous ids, "S1", "S2", in the order they first speak in that clip; an id means nothing outside its bookmark.
2. **Nothing is made up.** A word time the engine did not give is worked out (the word's share, by its length, of the speech it lies in, never through a pause) and marked `estimated`. A speaker nothing told apart is null. A row saved before this reads as it did: sentences with no words and no speaker.
3. **Chunks, not pieces.** The detector's pieces are packed into chunks of at most 28 s, and a chunk is cut at the longest pause in its last 14 s. Whisper reads each chunk whole, pauses included, so it punctuates with the sentence in front of it.
4. **A sentence ends** at punctuation the model wrote inside a chunk; at a chunk's edge only when the narrator paused at least 0.5 s there (below that, the model's full stop is taken off and the capital it gave an everyday word such as "Or" is put back; a name keeps its capital); and at a pause of 1.5 s with no punctuation, unless a comma says the sentence goes on. A pause counts only where its place is known: between measured words, or at a chunk's edge.
5. **The clip's edges.** Speech in the clip's first or last 0.3 s, and a last sentence with no end mark, is marked as cut. The words are left as heard; nothing is trimmed or guessed.
6. **The phone's service** is now asked for punctuation, its text is split by that punctuation, and its words get estimated times over the clip's loud stretches (loudness alone; it finds pauses, it is not a voice detector).
7. **Speakers come from sherpa-onnx's diarisation when the model folder holds the two voice models**, found by name (`segmentation`; `speaker`, `embedding`, `titanet`, `voxceleb`, `eres2net` or `campplus`). Without them no speaker is named.

## Not taken

- **Telling voices apart by pitch.** It needs no download, and it would call one narrator doing two voices two people and two narrators of like pitch one. Point 2 rules it out.
- **Decapitalising every chunk's first word.** It would lower names. Only a short list of everyday words is lowered.
- **Reading the phone service's word timing (Android 14).** Whether its times count from the clip or from each segment is not documented and could not be tried here.
- **A redesign of the portion screen** around words and voices: planned separately. The screen only gains the speaker beside each sentence's time.

## Consequences

- **The server has to serve three things for the full result**, and serves none of them today: a Whisper export with attention outputs (for measured word times), a speaker segmentation model and a speaker embedding model. The app downloads whatever files a model lists, so no app change is needed when they arrive. Until then every Whisper word is `estimated` and every speaker is null.
- A clip from the phone's service now has sentences where it had none, so the portion screen lists them. Their times are estimates.
- Rows already transcribed are not read again; they keep their old sentences.
- A corrected sentence keeps its word times when the number of words is the same, and otherwise shares its time out again as estimates.
- The Speech check's own-model test also answers `words`, `measuredWords` and `speakers`, which is how to see on a phone whether a model gives measured times.

**Checked.** JVM tests hold the packer, the word times from tokens and by estimate, the sentence rules, the speaker assignment, the loudness spans and the row's JSON both ways (`TranscriptBuildTest`, `SpeechSentencesTest`, `BookmarkPipelineTest`); Dart tests hold the map the app reads and the speaker on the portion screen. The sentence and packer tests were run with the rule taken out and failed (no mending at a chunk edge; no choice of the longest pause; a word estimated through a pause).

**Not tested.** Nothing was run on a phone. `WhisperTranscriber` and `PhoneSpeechTranscriber` were compiled against the sherpa-onnx 2.0.3 classes and an Android 14 jar outside Gradle, and never run: the shape of Whisper's tokens and times as sherpa-onnx returns them (a leading space starting a word, seconds from the chunk's start) is taken from the library and guarded (times that do not fit are refused and estimated instead), and the diarisation call has never met a model.
