package io.github.aaronified.tippani.listen.clips

import io.github.aaronified.tippani.listen.AbsError
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File

/// Turns a clip into words. Three engines, tried in this order by [TranscriberChain]: Tippani's own Whisper model
/// ([WhisperTranscriber], which also gives sentence times), the phone's on-device speech service, and the phone's
/// online one (only while the person allowed it; both are [PhoneSpeechTranscriber]).
interface Transcriber {
    /// Why the last [transcribe] returned null: a short code, never audio or text. Null before any failure.
    val lastError: String?

    /// True when this engine can run now.
    fun available(): Boolean

    /// The text of the clip in [language] (a BCP-47 tag, or null for English), or null when it cannot.
    suspend fun transcribe(clip: File, language: String?): String?

    suspend fun transcribe(clip: File): String? = transcribe(clip, null)

    /// The words with sentence times, or null when the engine cannot. An engine that gives no times answers the text
    /// with no sentences.
    suspend fun transcribeTimed(clip: File, language: String?): Transcript? =
        transcribe(clip, language)?.let { Transcript(it, emptyList()) }

    /// Lets go of what the engine holds between clips (a loaded model). Called when a run finishes.
    fun close() {}
}

/// Tries the engines in order. An engine that cannot run now is skipped; one that runs and fails (null) hands the clip
/// to the next; one that runs and hears nothing (an empty text) ends it, because that is an answer.
class TranscriberChain(private val engines: List<Transcriber>) : Transcriber {
    private var used: Transcriber? = null
    override val lastError: String? get() = used?.lastError ?: engines.lastOrNull()?.lastError
    override fun available(): Boolean = engines.any { it.available() }

    override suspend fun transcribe(clip: File, language: String?): String? = transcribeTimed(clip, language)?.text

    override suspend fun transcribeTimed(clip: File, language: String?): Transcript? {
        used = null
        for (e in engines) {
            if (!e.available()) continue
            used = e
            val t = e.transcribeTimed(clip, language)
            if (t != null) return t
        }
        return null
    }

    override fun close() = engines.forEach { it.close() }
}

/// What the phone can do with a clip, as Dart is told it.
enum class SpeechAvailability(val code: String) {
    ONDEVICE("ondevice"),
    ONLINE_ONLY("online_only"),
    NONE("none"),
}

object SpeechChoice {
    /// On-device always; the phone's default recogniser only when the person allowed online speech; else none.
    fun mayRun(avail: SpeechAvailability, allowOnline: Boolean): Boolean =
        avail == SpeechAvailability.ONDEVICE || (avail == SpeechAvailability.ONLINE_ONLY && allowOnline)

    /// The on-device recogniser exists but has no model for the language: try the phone's default recogniser
    /// online, when the person allowed it and there is one.
    fun retryOnline(error: String?, avail: SpeechAvailability, allowOnline: Boolean, onlineExists: Boolean): Boolean =
        error == "language" && avail == SpeechAvailability.ONDEVICE && allowOnline && onlineExists
}

/// The conditions a clip waits for. Each is read before every clip.
interface Gates {
    fun batteryPercent(): Int
    fun playing(): Boolean
    fun thermalOk(): Boolean
}

/// Why a run stopped early. The codes are what `transcribePending` returns.
enum class Refusal(val code: String) {
    BATTERY("battery"),
    PLAYING("playing"),
    THERMAL("thermal"),
    NO_ENGINE("no_engine"),
}

class RunResult(val done: Int, val left: Int, val refused: Refusal?) {
    fun toMap(): Map<String, Any?> = mapOf("done" to done, "left" to left, "refused" to refused?.code)
}

object GateRules {
    /// The first gate that says no, in the order they are cheapest to explain: playback, battery, heat.
    fun check(g: Gates, minBattery: Int): Refusal? = when {
        g.playing() -> Refusal.PLAYING
        g.batteryPercent() < minBattery -> Refusal.BATTERY
        !g.thermalOk() -> Refusal.THERMAL
        else -> null
    }
}

/// Moves clipped bookmarks to transcribed and titled, one clip at a time, with every gate checked before each.
///
/// It is idempotent: a row that already has a transcript is never transcribed again, words the reader typed while a
/// clip was being heard are not written over, and the title is only sent
/// once it has a bookmark on the server to change. Everything it needs from Android is passed in, so a JVM test
/// drives it.
class TranscriptionRunner(
    private val rows: BookmarkStore,
    private val gates: Gates,
    private val transcriber: Transcriber,
    private val minBattery: () -> Int,
    /// Makes a clip for a row that has none (slicing the downloaded file). False when it cannot.
    private val makeClip: suspend (BookmarkRow) -> Boolean,
    /// True while the tap is still capturing that row, so it is not yet waiting.
    private val capturing: (String) -> Boolean,
    /// Sends the ABS title. Throws [AbsError] when it cannot.
    private val sendTitle: suspend (itemId: String, time: Int, title: String) -> Unit,
    /// Sends queued ABS bookmarks first, so a title never races a create.
    private val flushBookmarks: suspend () -> Unit = {},
    private val onFinished: () -> Unit = {},
) {
    private val mutex = Mutex()

    /// Rows still to transcribe: clipped with no words, pending ones that could get a clip, and queued ones whose words
    /// the reader has cleared.
    fun waiting(): Int = rows.all().count { needsText(it) }

    /// A pending or queued row that had no audio to slice ("no_audio") is not retried by a general run, only when asked for
    /// by name ([force]), for instance after the book was downloaded.
    private fun needsText(r: BookmarkRow, force: Boolean = false): Boolean =
        r.transcript == null && (
            r.state == BookmarkState.CLIPPED ||
                ((r.state == BookmarkState.PENDING || r.state == BookmarkState.QUEUED) &&
                    !capturing(r.uuid) && (force || r.transcribeError != "no_audio"))
            )

    /// Runs until nothing is left or a gate says no. [only] limits it to one row (the "Transcribe" action).
    suspend fun run(only: String? = null): RunResult = mutex.withLock {
        var done = 0
        val tried = HashSet<String>()
        try {
            titleAll()
            while (true) {
                val next = rows.all().firstOrNull { needsText(it, only != null) && it.uuid !in tried && (only == null || it.uuid == only) } ?: break
                GateRules.check(gates, minBattery())?.let { return@withLock RunResult(done, waiting(), it) }
                if (!transcriber.available()) return@withLock RunResult(done, waiting(), Refusal.NO_ENGINE)
                tried.add(next.uuid)
                if (transcribeOne(next)) done++
            }
            RunResult(done, waiting(), null)
        } finally {
            onFinished()
        }
    }

    private suspend fun transcribeOne(first: BookmarkRow): Boolean {
        var row = first
        if (row.clipPath == null || !File(row.clipPath).isFile) {
            val made = try {
                makeClip(row)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                false
            }
            row = rows.get(row.uuid) ?: return false
            if (!made || row.clipPath == null) {
                rows.update(row.uuid) { if (it.transcript == null) it.copy(transcribeError = "no_audio") else it }
                return false
            }
        }
        val path = row.clipPath ?: return false
        val heard = try {
            transcriber.transcribeTimed(File(path), LanguageTag.of(row.language))
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            null
        }
        val text = heard?.text
        if (text.isNullOrBlank()) {
            val why = if (text == null) (transcriber.lastError ?: "failed") else "empty"
            rows.update(row.uuid) { if (it.transcript == null) it.copy(transcribeError = why) else it }
            return false
        }
        val saved = rows.update(row.uuid) {
            // The reader may have typed the words while the engine listened: theirs stay.
            if (it.transcript != null) return@update it
            // Only a clipped row moves forward; a row that moved on already (queued by Dart) keeps its state.
            it.copy(
                transcript = text.trim(),
                sentences = heard?.sentences ?: emptyList(),
                transcribeError = null,
                state = if (it.state == BookmarkState.CLIPPED || it.state == BookmarkState.PENDING) BookmarkState.TRANSCRIBED else it.state,
            )
        }
        if (saved != null) title(saved)
        return saved != null
    }

    private suspend fun titleAll() {
        val todo = rows.all().filter { it.transcript != null && !it.titleSent }
        if (todo.isEmpty()) return
        try {
            flushBookmarks()
        } catch (e: AbsError) {
        }
        for (r in todo) rows.get(r.uuid)?.let { title(it) }
    }

    /// Sends the title, once the ABS bookmark exists. Offline or refused leaves the row as it is for next time.
    private suspend fun title(r: BookmarkRow) {
        if (r.titleSent || r.transcript == null) return
        var fresh = rows.get(r.uuid) ?: return
        if (!fresh.absSynced) {
            // The create may still be queued: send it first, so the title cannot race it.
            try {
                flushBookmarks()
            } catch (e: AbsError) {
            }
            fresh = rows.get(r.uuid) ?: return
            if (!fresh.absSynced) return
        }
        // Read now and not before a send: the reader may have corrected the words while it ran.
        val excerpt = TitleExcerpt.of(fresh.transcript ?: return)
        if (fresh.titleSent || excerpt.isEmpty()) return
        try {
            sendTitle(fresh.itemId, fresh.time, excerpt)
        } catch (e: AbsError) {
            return
        }
        rows.update(r.uuid) {
            it.copy(titleSent = true, state = if (it.state == BookmarkState.TRANSCRIBED) BookmarkState.TITLED else it.state)
        }
    }
}
