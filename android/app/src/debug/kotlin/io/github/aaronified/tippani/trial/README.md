# trial

Debug-only measurement entry for the sherpa-onnx Whisper trial (branch `trial/whisper-sherpa`, not for merging).

- `WhisperTrialReceiver.kt`: a broadcast receiver. It loads `files/models/<model>/`, reads `files/wav/<name>`, runs Whisper (optionally behind Silero VAD) and writes load time, decode time, peak PSS, text and segments to `files/out/*.json`.

The sherpa-onnx AAR is not in git. Set `SHERPA_AAR` to the downloaded `sherpa-onnx-2.0.3.aar` before building.
