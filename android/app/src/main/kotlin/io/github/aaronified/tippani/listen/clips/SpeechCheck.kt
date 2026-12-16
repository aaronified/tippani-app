package io.github.aaronified.tippani.listen.clips

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.github.aaronified.tippani.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/// What the Speech check screen asks of the phone: what the speech service and its on-device model look like, and a
/// test of the recogniser on a short saved sample of speech (`res/raw/speech_check_sample.wav`, English, made with a
/// text-to-speech voice). Nothing here logs the words heard.
object SpeechCheck {
    /// True when [installed] holds [tag] or another region of the same language.
    fun hasModel(installed: List<String>, tag: String): Boolean {
        val lang = tag.substringBefore('-').lowercase()
        return installed.any { it.equals(tag, ignoreCase = true) || it.substringBefore('-').lowercase() == lang }
    }

    /// The label of the app that is the phone's speech service, or null when it cannot be read.
    fun serviceLabel(app: Context): String? = try {
        val flat = Settings.Secure.getString(app.contentResolver, "voice_recognition_service")
        val pkg = ComponentName.unflattenFromString(flat.orEmpty())?.packageName
        if (pkg == null) null else app.packageManager.getApplicationInfo(pkg, 0).loadLabel(app.packageManager).toString()
    } catch (e: Exception) {
        null
    }

    /// Main thread. [done] gets `availability` (`ondevice`, `online_only`, `none`), `service` (label or null),
    /// `language` (the tag asked about) and `modelInstalled` (true, false, or null when the phone cannot say).
    fun status(app: Context, language: String?, done: (Map<String, Any?>) -> Unit) {
        val tag = LanguageTag.of(language)
        val avail = speechAvailable(app)
        val base = mapOf("availability" to avail.code, "service" to serviceLabel(app), "language" to tag)
        if (avail != SpeechAvailability.ONDEVICE || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return done(base + ("modelInstalled" to null))
        }
        var answered = false
        var recognizer: SpeechRecognizer? = null
        val handler = Handler(Looper.getMainLooper())
        fun finish(installed: Boolean?) {
            if (answered) return
            answered = true
            try {
                recognizer?.destroy()
            } catch (e: Exception) {
            }
            done(base + ("modelInstalled" to installed))
        }
        try {
            val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(app)
            recognizer = r
            handler.postDelayed({ finish(null) }, 4000)
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, tag)
            r.checkRecognitionSupport(intent, app.mainExecutor, object : RecognitionSupportCallback {
                override fun onSupportResult(recognitionSupport: RecognitionSupport) {
                    finish(hasModel(recognitionSupport.installedOnDeviceLanguages, tag))
                }

                override fun onError(error: Int) = finish(null)
            })
        } catch (e: Exception) {
            finish(null)
        }
    }

    /// Runs the saved sample through Tippani's own model, the same [WhisperTranscriber] a clip goes through, and says what
    /// it cost. [clip] is a file to use instead of the sample (a measurement). Returns `text` (or null), `error`,
    /// `seconds` (voice detector and model), `loadSeconds`, `audioDecodeSeconds`, `audioSeconds`, `peakMb`, `sentences`,
    /// `starts` (each sentence's start and end in seconds), `words`, `measuredWords` (those the model timed itself) and
    /// `speakers` (voices told apart). The loaded model is let go afterwards.
    suspend fun testOwn(app: Context, clip: File? = null): Map<String, Any?> {
        val file = clip ?: File(app.cacheDir, "speech_check_sample.wav")
        if (clip == null) {
            try {
                withContext(Dispatchers.IO) {
                    app.resources.openRawResource(R.raw.speech_check_sample).use { input ->
                        file.outputStream().use { input.copyTo(it) }
                    }
                }
            } catch (e: Exception) {
                return mapOf("text" to null, "error" to "decode", "seconds" to 0.0)
            }
        }
        val engine = ClipGraph.whisper(app)
        try {
            val transcript = engine.transcribeTimed(file, null)
            val stats = engine.lastStats
            if (transcript == null || stats == null) {
                return mapOf("text" to null, "error" to (engine.lastError ?: "model_load"), "seconds" to 0.0)
            }
            return mapOf(
                "text" to transcript.text,
                "error" to null,
                "seconds" to stats.recogniseSeconds,
                "loadSeconds" to stats.loadSeconds,
                "audioDecodeSeconds" to stats.audioDecodeSeconds,
                "audioSeconds" to stats.audioSeconds,
                "peakMb" to stats.peakMb,
                "sentences" to transcript.sentences.size,
                "starts" to transcript.sentences.map { listOf(it.start, it.end) },
                "words" to stats.words,
                "measuredWords" to stats.measuredWords,
                "speakers" to stats.speakers,
            )
        } finally {
            engine.close()
        }
    }

    /// Runs the sample through the phone's recogniser: [online] false is the on-device route, true the default
    /// recogniser online. Returns `text` (or null), `error` (a short code or null) and `seconds` taken.
    suspend fun test(app: Context, online: Boolean): Map<String, Any?> {
        val file = File(app.cacheDir, "speech_check_sample.wav")
        try {
            withContext(Dispatchers.IO) {
                app.resources.openRawResource(R.raw.speech_check_sample).use { input ->
                    file.outputStream().use { input.copyTo(it) }
                }
            }
        } catch (e: Exception) {
            return mapOf("text" to null, "error" to "decode", "seconds" to 0.0)
        }
        val engine = PhoneSpeechTranscriber(app, { false }, forceOnline = online)
        val started = SystemClock.elapsedRealtime()
        val text = engine.transcribe(file, null)
        val seconds = (SystemClock.elapsedRealtime() - started) / 1000.0
        return mapOf("text" to text, "error" to if (text == null) (engine.lastError ?: "no_speech") else null, "seconds" to seconds)
    }
}
