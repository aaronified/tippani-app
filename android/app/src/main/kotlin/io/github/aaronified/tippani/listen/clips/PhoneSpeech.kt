package io.github.aaronified.tippani.listen.clips

import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume

/// What the phone's speech service can do for a clip. File audio needs Android 13 (API 33) or newer, so older
/// phones report none. Never throws.
fun speechAvailable(context: Context): SpeechAvailability {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return SpeechAvailability.NONE
    return try {
        when {
            SpeechRecognizer.isOnDeviceRecognitionAvailable(context) -> SpeechAvailability.ONDEVICE
            SpeechRecognizer.isRecognitionAvailable(context) -> SpeechAvailability.ONLINE_ONLY
            else -> SpeechAvailability.NONE
        }
    } catch (e: Exception) {
        SpeechAvailability.NONE
    }
}

/// Transcribes a clip with the phone's own `SpeechRecognizer`, feeding it the clip's audio through a pipe
/// (`EXTRA_AUDIO_SOURCE`, Android 13 and newer) instead of the microphone.
///
/// It prefers the on-device recogniser. The phone's default recogniser (which may send audio to a server) is
/// used only when there is no on-device one and [allowOnline] says yes. If the recogniser will not take file
/// audio, or fails, [transcribe] returns null with [lastError] set and the clip stays as it is. Nothing here logs
/// audio or text.
class PhoneSpeechTranscriber(
    private val context: Context,
    private val allowOnline: () -> Boolean,
    /// The Speech check screen's online test: skip the on-device recogniser and use the phone's default one, whatever
    /// the setting says (the screen has already asked the person). Never set by the clip pipeline.
    private val forceOnline: Boolean = false,
) : Transcriber {
    @Volatile
    override var lastError: String? = null
        private set

    override fun available(): Boolean = SpeechChoice.mayRun(speechAvailable(context), allowOnline())

    override suspend fun transcribe(clip: File, language: String?): String? = heard(clip, language)?.first

    /// The service gives words and nothing about when: no word times, no speakers. The words are given estimated times
    /// over the clip's loud stretches (so none runs through a pause) and are marked as estimated; sentences are those
    /// the service punctuated. No speaker is named.
    override suspend fun transcribeTimed(clip: File, language: String?): Transcript? {
        val (text, pcm) = heard(clip, language) ?: return null
        return withContext(Dispatchers.Default) { PlainTranscript.of(text, LoudSpans.of(pcm), pcm.size / CLIP_RATE.toDouble()) }
    }

    /// The text and the audio it was heard in, or null with [lastError] set.
    private suspend fun heard(clip: File, language: String?): Pair<String, ShortArray>? {
        lastError = null
        val avail = speechAvailable(context)
        if (forceOnline) {
            if (avail == SpeechAvailability.NONE || !onlineRecogniserExists()) {
                lastError = "no_recogniser"
                return null
            }
        } else if (!SpeechChoice.mayRun(avail, allowOnline())) {
            lastError = if (avail == SpeechAvailability.NONE) "no_recogniser" else "online_not_allowed"
            return null
        }
        val pcm = try {
            withContext(Dispatchers.IO) { PcmDecoder.decode(clip) }
        } catch (e: Exception) {
            lastError = "decode"
            return null
        }
        if (pcm.size < CLIP_RATE / 2) {
            lastError = "too_short"
            return null
        }
        val seconds = pcm.size / CLIP_RATE
        val tag = LanguageTag.of(language)
        val limit = (60L + seconds * 3L) * 1000L
        var result = withTimeoutOrNull(limit) {
            withContext(Dispatchers.Main) { recognise(pcm, tag, avail == SpeechAvailability.ONDEVICE && !forceOnline) }
        }
        // The on-device recogniser has no model for this language: ask the default one, online, if allowed.
        if (result == null && !forceOnline && SpeechChoice.retryOnline(lastError, avail, allowOnline(), onlineRecogniserExists())) {
            lastError = null
            result = withTimeoutOrNull(limit) {
                withContext(Dispatchers.Main) { recognise(pcm, tag, false) }
            }
        }
        if (result == null && lastError == null) lastError = "timeout"
        return result?.let { it to pcm }
    }

    private fun onlineRecogniserExists(): Boolean = try {
        SpeechRecognizer.isRecognitionAvailable(context)
    } catch (e: Exception) {
        false
    }

    /// Main thread: the recogniser must be created and called there.
    private suspend fun recognise(pcm: ShortArray, tag: String, onDevice: Boolean): String? =
        suspendCancellableCoroutine { cont ->
            var recognizer: SpeechRecognizer? = null
            var pipe: Array<ParcelFileDescriptor>? = null
            val segments = ArrayList<String>()
            var finished = false

            fun finish(text: String?, error: String?) {
                if (finished) return
                finished = true
                if (error != null) lastError = error
                try {
                    recognizer?.destroy()
                } catch (e: Exception) {
                }
                try {
                    pipe?.forEach { it.close() }
                } catch (e: Exception) {
                }
                if (cont.isActive) cont.resume(text)
            }

            fun joined(): String? = segments.joinToString(" ").trim().ifEmpty { null }

            fun first(b: Bundle?): String? =
                b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

            try {
                val r = if (onDevice && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
                } else {
                    SpeechRecognizer.createSpeechRecognizer(context)
                }
                recognizer = r
                val p = ParcelFileDescriptor.createPipe()
                pipe = p
                // The writer end fills the pipe on its own thread; closing it tells the recogniser the audio ended.
                Thread {
                    try {
                        ParcelFileDescriptor.AutoCloseOutputStream(p[1]).use { it.write(PcmDecoder.bytes(pcm)) }
                    } catch (e: Exception) {
                        // The recogniser closed its end early; its own callbacks report the outcome.
                    }
                }.start()
                r.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {}
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {}
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {}
                    override fun onPartialResults(partialResults: Bundle?) {}
                    override fun onEvent(eventType: Int, params: Bundle?) {}

                    override fun onResults(results: Bundle?) {
                        finish(joined() ?: first(results), null)
                    }

                    override fun onSegmentResults(segmentResults: Bundle) {
                        first(segmentResults)?.let { segments.add(it) }
                    }

                    override fun onEndOfSegmentedSession() {
                        val text = joined()
                        finish(text, if (text == null) "no_speech" else null)
                    }

                    override fun onError(error: Int) {
                        // Some words and then a timeout is still a result.
                        val text = joined()
                        finish(text, if (text == null) errorCode(error) else null)
                    }
                })
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, tag)
                    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, onDevice)
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, p[0])
                        putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                        putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, CLIP_RATE)
                        putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                        // Punctuation and capitals, where the service can: sentences are made from them.
                        putExtra(RecognizerIntent.EXTRA_ENABLE_FORMATTING, RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY)
                        // A clip is minutes long: ask for segments, so a pause in the speech does not end it.
                        putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, true)
                    }
                }
                r.startListening(intent)
            } catch (e: Exception) {
                finish(null, "unsupported")
            }
            cont.invokeOnCancellation {
                // Cancelled (playback started): stop the recogniser. Posted, as this may not be the main thread.
                android.os.Handler(android.os.Looper.getMainLooper()).post {
                    try {
                        recognizer?.cancel()
                        recognizer?.destroy()
                    } catch (e: Exception) {
                    }
                    try {
                        pipe?.forEach { it.close() }
                    } catch (e: Exception) {
                    }
                }
            }
        }

    private fun errorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "no_speech"
        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network"
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language"
        SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_AUDIO -> "unsupported"
        else -> "recogniser_$error"
    }
}
