package io.github.aaronified.tippani.listen.clips

import android.os.Debug
import android.os.SystemClock
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import com.k2fsa.sherpa.onnx.OfflineWhisperModelConfig
import com.k2fsa.sherpa.onnx.SileroVadModelConfig
import com.k2fsa.sherpa.onnx.Vad
import com.k2fsa.sherpa.onnx.VadModelConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.concurrent.thread

/// What the last run of [WhisperTranscriber] cost, for the Speech check screen. Never holds words.
class WhisperStats(
    /// Seconds to load the model (0 when it was already loaded).
    val loadSeconds: Double,
    /// Seconds to decode the clip's audio to 16 kHz mono.
    val audioDecodeSeconds: Double,
    /// Seconds the voice detector and the model took.
    val recogniseSeconds: Double,
    val audioSeconds: Double,
    /// The most memory the app used during the run (proportional set size, megabytes).
    val peakMb: Int,
    val sentences: Int,
)

/// Tippani's own speech model (ADR-0051, ADR-0052): OpenAI Whisper (English, int8) run by sherpa-onnx, with the Silero voice
/// detector in front of it. The model is a download kept in `filesDir/speech_models/<id>/` (Dart writes it, with a
/// `choice` file naming the model to use and a `ready.json` marker when a model is whole); nothing is in the APK.
///
/// A clip is decoded to 16 kHz mono, cut into speech pieces of at most 28 seconds by the detector (Whisper reads only
/// 30 seconds and writes tags like `[BLANK_AUDIO]` for silence), each piece is read, tag-only text is dropped, and the
/// pieces are grouped into sentences by their end punctuation with the first piece's start as the sentence's time.
/// English only: another language is refused with `language` so the chain goes on to the phone's service.
///
/// The model stays loaded between clips of one run and is let go by [close] (about 100 to 160 MB of files and 0.3 to
/// 0.55 GB of memory while loaded). Nothing here logs audio or text.
class WhisperTranscriber(
    private val modelsDir: File,
    private val threads: Int = Runtime.getRuntime().availableProcessors().coerceIn(1, 4),
) : Transcriber {
    @Volatile
    override var lastError: String? = null
        private set

    /// The cost of the last [transcribeTimed], or null before one.
    @Volatile
    var lastStats: WhisperStats? = null
        private set

    private val lock = Any()
    private var loaded: Loaded? = null

    private class Loaded(val id: String, val recognizer: OfflineRecognizer, val vadModel: String)

    /// The folder of the model to use, with its files, or null when none is whole. The chosen model first, then any.
    fun modelFolder(): Pair<File, ModelFiles>? {
        val chosen = File(modelsDir, "choice").takeIf { it.isFile }?.readText()?.trim().orEmpty()
        val dirs = modelsDir.listFiles { f -> f.isDirectory }?.sortedBy { if (it.name == chosen) 0 else 1 } ?: return null
        for (d in dirs) {
            if (!File(d, "ready.json").isFile) continue
            val files = ModelFiles.find(d.list()?.toList() ?: emptyList()) ?: continue
            return d to files
        }
        return null
    }

    override fun available(): Boolean = modelFolder() != null

    override suspend fun transcribe(clip: File, language: String?): String? = transcribeTimed(clip, language)?.text

    override suspend fun transcribeTimed(clip: File, language: String?): Transcript? {
        lastError = null
        if (!LanguageTag.of(language).startsWith("en")) {
            lastError = "language"
            return null
        }
        val found = modelFolder()
        if (found == null) {
            lastError = "model_files"
            return null
        }
        return withContext(Dispatchers.Default) { run(clip, found.first, found.second) }
    }

    private suspend fun run(clip: File, dir: File, files: ModelFiles): Transcript? {
        var peak = 0L
        var stop = false
        val sampler = thread(isDaemon = true) {
            val info = Debug.MemoryInfo()
            while (!stop) {
                Debug.getMemoryInfo(info)
                peak = maxOf(peak, info.totalPss.toLong())
                try {
                    Thread.sleep(50)
                } catch (e: InterruptedException) {
                    return@thread
                }
            }
        }
        try {
            val t0 = SystemClock.elapsedRealtime()
            val model = try {
                load(dir, files)
            } catch (e: Throwable) {
                lastError = "model_load"
                return null
            }
            val t1 = SystemClock.elapsedRealtime()
            val pcm = try {
                PcmDecoder.decode(clip)
            } catch (e: Exception) {
                lastError = "decode"
                return null
            }
            if (pcm.size < CLIP_RATE / 2) {
                lastError = "too_short"
                return null
            }
            val samples = FloatArray(pcm.size) { pcm[it] / 32768f }
            val t2 = SystemClock.elapsedRealtime()
            val fragments = try {
                recognise(model, samples)
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Throwable) {
                lastError = "model_load"
                return null
            }
            val t3 = SystemClock.elapsedRealtime()
            val sentences = SentenceGrouper.group(fragments)
            val text = sentences.joinToString(" ") { it.text }
            stop = true
            lastStats = WhisperStats(
                loadSeconds = (t1 - t0) / 1000.0,
                audioDecodeSeconds = (t2 - t1) / 1000.0,
                recogniseSeconds = (t3 - t2) / 1000.0,
                audioSeconds = samples.size / CLIP_RATE.toDouble(),
                peakMb = (peak / 1024).toInt(),
                sentences = sentences.size,
            )
            return Transcript(text, sentences)
        } finally {
            stop = true
            sampler.interrupt()
        }
    }

    private suspend fun recognise(model: Loaded, samples: FloatArray): List<Fragment> {
        val vad = Vad(
            null,
            VadModelConfig(
                sileroVadModelConfig = SileroVadModelConfig(
                    model = model.vadModel,
                    threshold = 0.5f,
                    minSilenceDuration = 0.4f,
                    minSpeechDuration = 0.25f,
                    windowSize = VAD_WINDOW,
                    maxSpeechDuration = MAX_PIECE_SECONDS,
                ),
                sampleRate = CLIP_RATE,
                numThreads = 1,
                provider = "cpu",
            ),
        )
        val out = ArrayList<Fragment>()
        try {
            var i = 0
            while (i + VAD_WINDOW <= samples.size) {
                vad.acceptWaveform(samples.copyOfRange(i, i + VAD_WINDOW))
                i += VAD_WINDOW
            }
            vad.flush()
            while (!vad.empty()) {
                currentCoroutineContext().ensureActive()
                val piece = vad.front()
                vad.pop()
                val stream = model.recognizer.createStream()
                try {
                    stream.acceptWaveform(piece.samples, CLIP_RATE)
                    model.recognizer.decode(stream)
                    val start = piece.start / CLIP_RATE.toDouble()
                    out.add(Fragment(model.recognizer.getResult(stream).text, start, start + piece.samples.size / CLIP_RATE.toDouble()))
                } finally {
                    stream.release()
                }
            }
        } finally {
            vad.release()
        }
        return out
    }

    private fun load(dir: File, files: ModelFiles): Loaded = synchronized(lock) {
        loaded?.takeIf { it.id == dir.name }?.let { return it }
        loaded?.recognizer?.release()
        loaded = null
        val config = OfflineRecognizerConfig(
            modelConfig = OfflineModelConfig(
                whisper = OfflineWhisperModelConfig(
                    encoder = File(dir, files.encoder).path,
                    decoder = File(dir, files.decoder).path,
                    language = "en",
                    task = "transcribe",
                ),
                tokens = File(dir, files.tokens).path,
                numThreads = threads,
                debug = false,
                provider = "cpu",
            ),
        )
        Loaded(dir.name, OfflineRecognizer(null, config), File(dir, files.vad).path).also { loaded = it }
    }

    /// Lets go of the loaded model.
    override fun close() = synchronized(lock) {
        loaded?.recognizer?.release()
        loaded = null
    }

    companion object {
        const val MAX_PIECE_SECONDS = 28f
        private const val VAD_WINDOW = 512
    }
}
