# assets/licences

The licence texts of what Tippani's own speech model is made of. `lib/listen/speech/speech_licences.dart` lists them among the app's open-source licences (Settings, the version line at the bottom), and `test/listen/speech_licences_test.dart` checks that each loads.

- `sherpa-onnx.txt`: Apache-2.0, from the `v2.0.3` tag of k2-fsa/sherpa-onnx. The engine, in the APK.
- `onnxruntime.txt`: MIT, Microsoft Corporation. The runtime inside sherpa-onnx's native library, in the APK. The text is the standard MIT text with that copyright line: the project's repository did not answer when it was fetched.
- `whisper.txt`: MIT, OpenAI, from the project's repository. The model weights are a download from the server, not in the APK. The Hugging Face card of `openai/whisper-tiny.en` says Apache-2.0 instead; both are free software licences and GPL-3.0 compatible.
- `silero-vad.txt`: MIT, Silero Team. The voice detector model, downloaded with the model.
