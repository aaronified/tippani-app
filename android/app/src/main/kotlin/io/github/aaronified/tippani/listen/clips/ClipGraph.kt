package io.github.aaronified.tippani.listen.clips

import android.content.Context
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import io.flutter.plugin.common.EventChannel
import io.github.aaronified.tippani.listen.DownloadGraph
import io.github.aaronified.tippani.listen.ListenGraph
import io.github.aaronified.tippani.listen.PrefsKeyValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/// True while a book is playing or about to (play pressed, still buffering). Transcription never runs while it
/// is set, and starting playback cancels a run.
object PlaybackFlag {
    @Volatile
    var active = false
}

/// The process-wide pieces of the clip pipeline: the rows, the clip folder, the transcription runner. Separate
/// from `ListenGraph` so the two do not share a file.
object ClipGraph {
    @Volatile
    private var storeInstance: BookmarkStore? = null

    @Volatile
    private var runnerInstance: TranscriptionRunner? = null

    @Volatile
    private var finisherInstance: ClipFinisher? = null

    @Volatile
    private var whisperInstance: WhisperTranscriber? = null

    /// The player's recorder while a service is running; null otherwise.
    @Volatile
    var recorder: ClipRecorder? = null

    fun store(context: Context): BookmarkStore =
        storeInstance ?: synchronized(this) {
            val app = context.applicationContext
            storeInstance ?: BookmarkStore(PrefsKeyValue(app, PREFS)).also {
                it.listener = { BookmarkHub.changed(app) }
                storeInstance = it
            }
        }

    fun meta(context: Context): ItemMetaStore = ItemMetaStore(PrefsKeyValue(context, PREFS))

    fun clipsDir(context: Context): File = File(context.applicationContext.filesDir, "listen/clips")

    fun clipFile(context: Context, uuid: String): File = File(clipsDir(context), "${uuid.filter { it.isLetterOrDigit() || it == '-' }}.m4a")

    fun flusher(context: Context): BookmarkFlusher {
        val app = context.applicationContext
        val net = ListenGraph.net(app)
        return BookmarkFlusher(ListenGraph.store(app).bookmarks, store(app)) { item, time, title -> net.createBookmark(item, time, title) }
    }

    fun finisher(context: Context): ClipFinisher =
        finisherInstance ?: synchronized(this) {
            finisherInstance ?: ClipFinisher(context.applicationContext).also { finisherInstance = it }
        }

    /// Tippani's own model, one for the process so a run's clips share the loaded model.
    fun whisper(context: Context): WhisperTranscriber =
        whisperInstance ?: synchronized(this) {
            whisperInstance ?: WhisperTranscriber(modelsDir(context)).also { whisperInstance = it }
        }

    /// Where the downloaded speech model lives (Dart's `SpeechModelManager` writes it).
    fun modelsDir(context: Context): File = File(context.applicationContext.filesDir, "speech_models")

    fun runner(context: Context): TranscriptionRunner =
        runnerInstance ?: synchronized(this) {
            val app = context.applicationContext
            runnerInstance ?: TranscriptionRunner(
                rows = store(app),
                gates = AndroidGates(app),
                // Tippani's own model first, then the phone's service (on the phone, or online only when allowed).
                transcriber = TranscriberChain(
                    listOf(whisper(app), PhoneSpeechTranscriber(app, allowOnline = { ListenGraph.store(app).settings.allowOnlineSpeech })),
                ),
                minBattery = { ListenGraph.store(app).settings.minBatteryPercent },
                makeClip = { finisher(app).sliceAndSave(it) },
                capturing = { recorder?.isCapturing(it) ?: false },
                sendTitle = { item, time, title -> ListenGraph.net(app).updateBookmarkTitle(item, time, title) },
                flushBookmarks = { flusher(app).flush() },
                onFinished = {
                    whisper(app).close()
                    BookmarkHub.changed(app)
                },
            ).also { runnerInstance = it }
        }

    private const val PREFS = "listen_bookmarks"
}

/// Battery, playback and heat, read from the system when asked.
class AndroidGates(private val app: Context) : Gates {
    override fun batteryPercent(): Int {
        val level = try {
            (app.getSystemService(Context.BATTERY_SERVICE) as BatteryManager).getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        } catch (e: Exception) {
            0
        }
        // Unknown counts as full: a phone that cannot say should not block the work for ever.
        return if (level <= 0) 100 else level
    }

    override fun playing(): Boolean = PlaybackFlag.active

    override fun thermalOk(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return true
        return try {
            (app.getSystemService(Context.POWER_SERVICE) as PowerManager).currentThermalStatus < PowerManager.THERMAL_STATUS_SEVERE
        } catch (e: Exception) {
            true
        }
    }
}

/// Turns a finished capture into a clip file and moves its row to `clipped`. Runs on its own IO scope.
class ClipFinisher(private val app: Context) : ClipSink {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val rows get() = ClipGraph.store(app)

    override fun finished(clip: FinishedClip) {
        scope.launch {
            try {
                handle(clip)
            } catch (e: Exception) {
                rows.update(clip.uuid) { if (it.clipPath == null) it.copy(transcribeError = "encode") else it }
            }
        }
    }

    /// [sliceAndSave] off the caller's thread, for a press the ring could not serve.
    fun sliceAndSaveAsync(row: BookmarkRow) {
        scope.launch {
            try {
                sliceAndSave(row)
            } catch (e: Exception) {
                rows.update(row.uuid) { if (it.clipPath == null) it.copy(transcribeError = "encode") else it }
            }
        }
    }

    private fun handle(clip: FinishedClip) {
        val row = rows.get(clip.uuid) ?: return
        if (row.clipPath != null) return
        var pcm = clip.pcm
        var start = (row.positionSeconds - clip.haveBeforeSeconds).coerceAtLeast(0.0)
        if (WindowMath.needsFileFallback(clip.haveBeforeSeconds, clip.wantedBeforeSeconds)) {
            slice(row)?.let { if (it.first.size > pcm.size) { pcm = it.first; start = it.second } }
        }
        save(row, pcm, start)
    }

    /// Slices the downloaded files around the row's position (design B), for a bookmark whose audio the ring never
    /// had. False when the book is not on the phone or the codec fails.
    fun sliceAndSave(row: BookmarkRow): Boolean {
        val (pcm, start) = slice(row) ?: return false
        return save(row, pcm, start)
    }

    /// The samples and the book time they start at.
    private fun slice(row: BookmarkRow): Pair<ShortArray, Double>? {
        val s = ListenGraph.store(app).settings
        val rec = DownloadGraph.manager(app).localBook(row.itemId) ?: return null
        val (from, to) = WindowMath.fileWindow(row.positionSeconds, s.bookmarkWindowBeforeSeconds, s.bookmarkWindowAfterSeconds, rec.duration)
        val spans = TrackRanges.overlap(rec.tracks.map { it.offset }, rec.tracks.map { it.duration }, from, to)
        if (spans.isEmpty()) return null
        val out = ShortArrayBuilder(((to - from) * CLIP_RATE).toInt().coerceAtLeast(16))
        return try {
            for (sp in spans) {
                val f = DownloadGraph.manager(app).file(row.itemId, rec.tracks[sp.index])
                out.addAll(PcmDecoder.decodeRange(f, sp.fromUs, sp.toUs))
            }
            out.toArray() to from
        } catch (e: Exception) {
            null
        }
    }

    private fun save(row: BookmarkRow, pcm: ShortArray, clipStart: Double): Boolean {
        if (pcm.size < WindowMath.MIN_CLIP_SECONDS * CLIP_RATE) {
            rows.update(row.uuid) { if (it.clipPath == null) it.copy(transcribeError = "no_audio") else it }
            return false
        }
        val file = ClipGraph.clipFile(app, row.uuid)
        AacClip.encode(pcm, file)
        val saved = rows.update(row.uuid) {
            if (it.clipPath != null) it else it.copy(
                clipPath = file.path,
                clipStart = clipStart,
                clipSeconds = pcm.size.toDouble() / CLIP_RATE,
                transcribeError = null,
                state = if (it.state == BookmarkState.PENDING) BookmarkState.CLIPPED else it.state,
            )
        }
        // The row was deleted while the clip was being made: the clip goes too.
        if (saved == null) file.delete() else TranscriptionJobs.schedule(app)
        return saved != null
    }
}

/// Sends the rows to Dart (EventChannel `listen_bookmarks`): the full list on every change.
object BookmarkHub {
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null

    fun setSink(s: EventChannel.EventSink?) {
        sink = s
    }

    /// Any thread.
    fun changed(app: Context) {
        main.post { sink?.success(ClipGraph.store(app).snapshot()) }
    }
}

/// The WorkManager job: runs only on a charger and not on a low battery, and the runner checks the battery,
/// playback and heat again before every clip.
object TranscriptionJobs {
    const val NAME = "listen-transcribe"

    /// Queues the job if any clip is waiting. KEEP: one queued job is enough, it runs until nothing is left.
    fun schedule(context: Context) {
        val app = context.applicationContext
        try {
            if (ClipGraph.runner(app).waiting() == 0) return
            val request = OneTimeWorkRequestBuilder<TranscribeWorker>()
                .setConstraints(Constraints.Builder().setRequiresCharging(true).setRequiresBatteryNotLow(true).build())
                .build()
            WorkManager.getInstance(app).enqueueUniqueWork(NAME, ExistingWorkPolicy.KEEP, request)
        } catch (e: Exception) {
            // Without the job a clip waits for its work's page to be opened, which runs it on demand.
        }
    }

    fun cancel(context: Context) {
        try {
            WorkManager.getInstance(context.applicationContext).cancelUniqueWork(NAME)
        } catch (e: Exception) {
        }
    }
}

class TranscribeWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        ClipGraph.runner(applicationContext).run()
        return Result.success()
    }
}

/// Runs started from the foreground (a work's page with clips waiting, "Transcribe now") and the cancel that
/// playback sends.
object TranscriptionHub {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val main = Handler(Looper.getMainLooper())
    private val jobs = ConcurrentHashMap.newKeySet<Job>()

    /// Runs the runner and calls [done] on the main thread. A run cancelled by playback answers `playing`.
    fun run(app: Context, only: String?, done: (RunResult) -> Unit) {
        val runner = ClipGraph.runner(app)
        var job: Job? = null
        val started = scope.launch(start = CoroutineStart.LAZY) {
            val r = try {
                runner.run(only)
            } catch (e: CancellationException) {
                RunResult(0, runner.waiting(), Refusal.PLAYING)
            } catch (e: Exception) {
                RunResult(0, runner.waiting(), null)
            }
            job?.let { jobs.remove(it) }
            main.post { done(r) }
        }
        job = started
        jobs.add(started)
        started.start()
    }

    /// Playback started: stop any run, and cancel the queued job. It is queued again when playback pauses.
    fun playbackStarted(app: Context) {
        jobs.forEach { it.cancel() }
        TranscriptionJobs.cancel(app)
    }
}
