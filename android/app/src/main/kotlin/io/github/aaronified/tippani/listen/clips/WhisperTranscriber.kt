package io.github.aaronified.tippani.listen.clips

import android.os.Debug
import android.os.SystemClock
import com.k2fsa.sherpa.onnx.FastClusteringConfig
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import com.k2fsa.sherpa.onnx.OfflineSpeakerDiarization
import com.k2fsa.sherpa.onnx.OfflineSpeakerDiarizationConfig
import com.k2fsa.sherpa.onnx.OfflineSpeakerSegmentationModelConfig
import com.k2fsa.sherpa.onnx.OfflineSpeakerSegmentationPyannoteModelConfig
import com.k2fsa.sherpa.onnx.OfflineWhisperModelConfig
import com.k2fsa.sherpa.onnx.SileroVadModelConfig
import com.k2fsa.sherpa.onnx.SpeakerEmbeddingExtractorConfig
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
    /// How many words came back, how many of them with a time the model measured, and how many voices were told apart.
    val words: Int = 0,
    val measuredWords: Int = 0,
    val speakers: Int = 0,
)

/// Tippani's own speech model (ADR-0051, ADR-0052): OpenAI Whisper (English, int8) run by sherpa-onnx, with the Silero voice
/// detector in front of it. The model is a download kept in `filesDir/speech_models/<id>/` (Dart writes it, with a
/// `choice` file naming the model to use and a `ready.json` marker when a model is whole); nothing is in the APK.
///
/// A clip is decoded to 16 kHz mono. The detector finds the speech, and its pieces are packed into chunks of at most 28
/// seconds, each cut at the longest pause near its end ([ChunkPacker]); Whisper reads only 30 seconds, and reads a
/// piece cut at a breath as if it were a whole sentence. Each chunk is read whole, with the pauses inside it, so the
/// model writes the punctuation with the sentence in front of it. Sentences are then made from that punctuation and
/// the pauses ([SentenceBuilder]).
///
/// Word times: the model is asked for the time of every token (`enableTokenTimestamps`). A model exported with its
/// attention outputs gives them, and they are kept as measured. A model exported without gives none; its words are then
/// shared over the chunk's speech by length and marked estimated.
///
/// Speakers: when the model folder also holds a speaker segmentation model and a speaker embedding model
/// ([ModelFiles.canTellVoices]), sherpa-onnx's speaker diarisation runs over the clip and each word and sentence is
/// given its voice ("S1", "S2"). Without those two files no speaker is named.
///
/// Language: an English-only (`.en`) model reads English and refuses another language with `language`, so the chain goes
/// on to the phone's service; a multilingual model (the attention exports) is given the clip's own language.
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

    private class Loaded(val id: String, val language: String, val recognizer: OfflineRecognizer, val vadModel: String)

    /// The folder of the model to use, with its files, or null when none is whole. The model the reader chose (the
    /// `choice` file the settings write) comes first, then any other; when [language] is given, a model that cannot read
    /// it (an English-only one asked for German) is passed over, so a multilingual model that is on the phone serves it.
    fun modelFolder(language: String? = null): Pair<File, ModelFiles>? {
        val chosen = File(modelsDir, "choice").takeIf { it.isFile }?.readText()?.trim().orEmpty()
        val dirs = modelsDir.listFiles { f -> f.isDirectory }?.sortedBy { if (it.name == chosen) 0 else 1 } ?: return null
        for (d in dirs) {
            if (!File(d, "ready.json").isFile) continue
            val files = ModelFiles.find(d.list()?.toList() ?: emptyList()) ?: continue
            if (language != null && files.languageFor(language) == null) continue
            return d to files
        }
        return null
    }

    override fun available(): Boolean = modelFolder() != null

    override suspend fun transcribe(clip: File, language: String?): String? = transcribeTimed(clip, language)?.text

    override suspend fun transcribeTimed(clip: File, language: String?): Transcript? {
        lastError = null
        val found = modelFolder(language)
        if (found == null) {
            // Nothing whole at all is a missing model; something whole that cannot read this language is `language`.
            lastError = if (modelFolder() == null) "model_files" else "language"
            return null
        }
        val code = found.second.languageFor(language)
        if (code == null) {
            lastError = "language"
            return null
        }
        return withContext(Dispatchers.Default) { run(clip, found.first, found.second, code) }
    }

    private suspend fun run(clip: File, dir: File, files: ModelFiles, code: String): Transcript? {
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
                load(dir, files, code)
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
            val chunks = try {
                recognise(model, samples)
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Throwable) {
                lastError = "model_load"
                return null
            }
            val audioSeconds = samples.size / CLIP_RATE.toDouble()
            val plain = SentenceBuilder.build(chunks, audioSeconds)
            // The voices are an extra: a clip whose voices cannot be told apart still has its words.
            val turns = if (plain.isEmpty()) emptyList() else try {
                voices(dir, files, samples)
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Throwable) {
                emptyList()
            }
            val sentences = Speakers.assign(plain, turns)
            val t3 = SystemClock.elapsedRealtime()
            val text = SentenceBuilder.text(sentences)
            stop = true
            lastStats = WhisperStats(
                loadSeconds = (t1 - t0) / 1000.0,
                audioDecodeSeconds = (t2 - t1) / 1000.0,
                recogniseSeconds = (t3 - t2) / 1000.0,
                audioSeconds = audioSeconds,
                peakMb = (peak / 1024).toInt(),
                sentences = sentences.size,
                words = sentences.sumOf { it.words.size },
                measuredWords = sentences.sumOf { s -> s.words.count { !it.estimated } },
                speakers = sentences.mapNotNull { it.speaker }.toSet().size,
            )
            return Transcript(text, sentences)
        } finally {
            stop = true
            sampler.interrupt()
        }
    }

    /// The speech of the clip, as the detector hears it.
    private fun speech(model: Loaded, samples: FloatArray): List<Span> {
        val vad = Vad(
            null,
            VadModelConfig(
                sileroVadModelConfig = SileroVadModelConfig(
                    model = model.vadModel,
                    threshold = 0.5f,
                    // Short, so every pause is a place a chunk may be cut; a piece is no longer read alone.
                    minSilenceDuration = 0.3f,
                    minSpeechDuration = 0.25f,
                    windowSize = VAD_WINDOW,
                    maxSpeechDuration = MAX_PIECE_SECONDS,
                ),
                sampleRate = CLIP_RATE,
                numThreads = 1,
                provider = "cpu",
            ),
        )
        val out = ArrayList<Span>()
        try {
            var i = 0
            while (i + VAD_WINDOW <= samples.size) {
                vad.acceptWaveform(samples.copyOfRange(i, i + VAD_WINDOW))
                i += VAD_WINDOW
            }
            vad.flush()
            while (!vad.empty()) {
                val piece = vad.front()
                vad.pop()
                val start = piece.start / CLIP_RATE.toDouble()
                out.add(Span(start, start + piece.samples.size / CLIP_RATE.toDouble()))
            }
        } finally {
            vad.release()
        }
        return out
    }

    private suspend fun recognise(model: Loaded, samples: FloatArray): List<ChunkWords> {
        val out = ArrayList<ChunkWords>()
        val chunks = ChunkPacker.pack(speech(model, samples), MAX_PIECE_SECONDS.toDouble())
        // Room each side, so a word at the detector's edge is read too.
        val windows = ChunkPacker.windows(chunks, samples.size / CLIP_RATE.toDouble())
        for ((spans, window) in chunks.zip(windows)) {
            currentCoroutineContext().ensureActive()
            val from = (window.start * CLIP_RATE).toInt().coerceIn(0, samples.size)
            val to = (window.end * CLIP_RATE).toInt().coerceIn(from, samples.size)
            if (to - from < CLIP_RATE / 10) continue
            val stream = model.recognizer.createStream()
            try {
                stream.acceptWaveform(samples.copyOfRange(from, to), CLIP_RATE)
                model.recognizer.decode(stream)
                val r = model.recognizer.getResult(stream)
                val text = BracketTags.clean(r.text)
                if (text.isEmpty()) continue
                val words = WordTimes.fromTokens(text, r.tokens.toList(), r.timestamps, r.durations, from / CLIP_RATE.toDouble(), spans)
                    ?: WordTimes.estimate(text, spans)
                out.add(ChunkWords(words))
            } finally {
                stream.release()
            }
        }
        return out
    }

    /// Who speaks when, or nothing when the folder has no voice models. The diarisation model is loaded for the one
    /// clip and let go.
    private fun voices(dir: File, files: ModelFiles, samples: FloatArray): List<SpeakerTurn> {
        val segmentation = files.segmentation ?: return emptyList()
        val speaker = files.speaker ?: return emptyList()
        val config = OfflineSpeakerDiarizationConfig(
            segmentation = OfflineSpeakerSegmentationModelConfig(
                pyannote = OfflineSpeakerSegmentationPyannoteModelConfig(model = File(dir, segmentation).path),
                numThreads = threads,
                debug = false,
                provider = "cpu",
            ),
            embedding = SpeakerEmbeddingExtractorConfig(model = File(dir, speaker).path, numThreads = threads, debug = false, provider = "cpu"),
            // The number of voices is not known: the clustering finds it.
            clustering = FastClusteringConfig(numClusters = -1, threshold = 0.5f),
            minDurationOn = 0.3f,
            minDurationOff = 0.5f,
        )
        val diariser = OfflineSpeakerDiarization(null, config)
        try {
            return diariser.process(samples).map { SpeakerTurn(it.start.toDouble(), it.end.toDouble(), it.speaker) }
        } finally {
            diariser.release()
        }
    }

    private fun load(dir: File, files: ModelFiles, code: String): Loaded = synchronized(lock) {
        loaded?.takeIf { it.id == dir.name && it.language == code }?.let { return it }
        loaded?.recognizer?.release()
        loaded = null
        val config = OfflineRecognizerConfig(
            modelConfig = OfflineModelConfig(
                whisper = OfflineWhisperModelConfig(
                    encoder = File(dir, files.encoder).path,
                    decoder = File(dir, files.decoder).path,
                    language = code,
                    task = "transcribe",
                    // Harmless on a model exported without attention outputs: it then gives no times.
                    enableTokenTimestamps = true,
                ),
                tokens = File(dir, files.tokens).path,
                numThreads = threads,
                debug = false,
                provider = "cpu",
            ),
        )
        Loaded(dir.name, code, OfflineRecognizer(null, config), File(dir, files.vad).path).also { loaded = it }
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
