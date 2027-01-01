package io.github.aaronified.tippani.listen.clips

import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong

/// The pure parts of the clip pipeline. Nothing here touches Android, so a JVM test covers all of it.

/// What the speech recogniser and the clip file use: 16 kHz, mono, 16-bit.
const val CLIP_RATE = 16_000

/// Window and ring sizes. The ring holds the longest window the settings allow.
object WindowMath {
    const val MIN_SECONDS = 10
    const val MAX_SECONDS = 180
    const val RING_SECONDS = 180

    /// A shorter clip than this is not worth encoding or transcribing.
    const val MIN_CLIP_SECONDS = 1.0

    fun clampSeconds(v: Int): Int = v.coerceIn(MIN_SECONDS, MAX_SECONDS)

    fun secondsToSamples(s: Double): Long = (s * CLIP_RATE).roundToLong()

    /// First sample of the clip: [before] seconds ahead of the press, but never before what the ring still holds.
    fun startSample(press: Long, beforeSeconds: Int, firstAvailable: Long): Long =
        max(firstAvailable, press - beforeSeconds.toLong() * CLIP_RATE)

    fun endSample(press: Long, afterSeconds: Int): Long = press + afterSeconds.toLong() * CLIP_RATE

    /// The seconds of lead-in the clip should have: the window, or less when the press is near the book's start.
    fun wantedBefore(beforeSeconds: Int, positionSeconds: Double): Double = min(beforeSeconds.toDouble(), max(0.0, positionSeconds))

    /// True when the ring gave clearly less lead-in than was wanted (right after a seek, or a short buffer), so
    /// the downloaded file should be sliced instead.
    fun needsFileFallback(haveBeforeSeconds: Double, wantedBeforeSeconds: Double): Boolean =
        wantedBeforeSeconds - haveBeforeSeconds > 2.0

    /// The book-time window of a file slice: [before] ahead and [after] behind the press, kept inside the book.
    fun fileWindow(positionSeconds: Double, beforeSeconds: Int, afterSeconds: Int, durationSeconds: Double): Pair<Double, Double> {
        val start = max(0.0, positionSeconds - beforeSeconds)
        val rawEnd = positionSeconds + afterSeconds
        val end = if (durationSeconds > 0) min(durationSeconds, rawEnd) else rawEnd
        return start to max(start, end)
    }
}

/// Turns interleaved 16-bit audio of any rate and channel count into mono at 16 kHz, a block at a time.
///
/// Channels are averaged. Each output sample is the mean of the input samples that fall into its interval (a box
/// filter, so a 44.1 kHz source is not aliased badly); with a source slower than 16 kHz an output sample with no
/// input of its own repeats the last value. 16 kHz mono passes through unchanged.
class PcmResampler(private val inRate: Int, private val channels: Int) {
    private val step = inRate.toDouble() / CLIP_RATE
    private var index = 0L
    private var nextEdge = step
    private var acc = 0.0
    private var count = 0
    private var last = 0.0

    /// Frames in [interleaved] ([length] shorts, a whole number of frames) in, mono samples at 16 kHz out.
    fun feed(interleaved: ShortArray, length: Int = interleaved.size): ShortArray {
        val frames = length / channels
        val out = ShortArrayBuilder(frames / max(1, step.toInt()) + 4)
        for (f in 0 until frames) {
            var sum = 0
            for (c in 0 until channels) sum += interleaved[f * channels + c].toInt()
            val mono = sum.toDouble() / channels
            acc += mono
            count++
            index++
            while (index >= nextEdge - 1e-9) {
                val v = if (count > 0) acc / count else last
                last = v
                out.add(v.roundToLong().coerceIn(-32768, 32767).toShort())
                acc = 0.0
                count = 0
                nextEdge += step
                // A source slower than the target owes more outputs from the same input sample.
                if (step >= 1.0) break
            }
        }
        return out.toArray()
    }
}

/// A growable ShortArray.
class ShortArrayBuilder(initial: Int = 1024) {
    private var data = ShortArray(max(16, initial))
    var size = 0
        private set

    fun add(v: Short) {
        if (size == data.size) data = data.copyOf(data.size * 2)
        data[size++] = v
    }

    fun addAll(a: ShortArray) {
        if (size + a.size > data.size) data = data.copyOf(max(data.size * 2, size + a.size))
        System.arraycopy(a, 0, data, size, a.size)
        size += a.size
    }

    fun toArray(): ShortArray = data.copyOf(size)
}

/// Where a sample sits on the media clock: [mediaUs] is the media time of the buffer that began at [sample].
class Anchor(val sample: Long, val mediaUs: Long)

/// The ring of the last [capacity] samples (16 kHz mono) the tap heard, with the media time of its buffers.
///
/// Sample numbers only grow, so a clip can say "from sample N" and tell when the ring has dropped it. [clear] (a
/// seek) leaves a gap: nothing before it can be read, and [epoch] changes so a clip in progress can tell. Every
/// method is thread-safe: the playback thread writes, the main thread and the encoder read.
class PcmRing(val capacity: Int = WindowMath.RING_SECONDS * CLIP_RATE) {
    private val buf = ShortArray(capacity)
    private val anchors = ArrayDeque<Anchor>()

    /// Called just before the ring is cleared, so a clip in progress can take what it has not read yet.
    @Volatile
    var beforeClear: (() -> Unit)? = null

    var written = 0L
        @Synchronized get
        private set

    var epoch = 0
        @Synchronized get
        private set

    private var validFrom = 0L

    @Synchronized
    fun firstAvailable(): Long = max(validFrom, written - capacity)

    @Synchronized
    fun isEmpty(): Boolean = written <= firstAvailable()

    @Synchronized
    fun append(src: ShortArray, length: Int = src.size) {
        var from = 0
        var n = length
        // More than a whole ring in one go: only the tail matters.
        if (n > capacity) {
            from = n - capacity
            written += from
            n = capacity
        }
        var pos = (written % capacity).toInt()
        var left = n
        var s = from
        while (left > 0) {
            val chunk = min(left, capacity - pos)
            System.arraycopy(src, s, buf, pos, chunk)
            pos = (pos + chunk) % capacity
            s += chunk
            left -= chunk
        }
        written += n
        dropOldAnchors()
    }

    /// Notes that the next sample written is the start of a buffer at media time [mediaUs].
    @Synchronized
    fun anchor(mediaUs: Long) {
        anchors.addLast(Anchor(written, mediaUs))
        if (anchors.size > MAX_ANCHORS) anchors.removeFirst()
    }

    /// Runs on the writing thread, so nothing is written between the hook and the clear. The hook runs outside the
    /// ring's lock, because it reads the ring (lock order: the reader's lock, then the ring's).
    fun clear() {
        beforeClear?.invoke()
        synchronized(this) {
            validFrom = written
            epoch++
            anchors.clear()
        }
    }

    /// The samples in [from, to), cut to what the ring still holds. Empty when none of it is held.
    @Synchronized
    fun read(from: Long, to: Long): ShortArray {
        val a = max(from, firstAvailable())
        val b = min(to, written)
        if (b <= a) return ShortArray(0)
        val out = ShortArray((b - a).toInt())
        var pos = (a % capacity).toInt()
        var done = 0
        while (done < out.size) {
            val chunk = min(out.size - done, capacity - pos)
            System.arraycopy(buf, pos, out, done, chunk)
            pos = (pos + chunk) % capacity
            done += chunk
        }
        return out
    }

    /// The sample at media time [mediaUs], from the nearest anchor at or before it. Null with no anchor.
    @Synchronized
    fun sampleFor(mediaUs: Long): Long? {
        if (anchors.isEmpty()) return null
        var a = anchors.first()
        for (x in anchors) {
            if (x.mediaUs <= mediaUs) a = x else break
        }
        return a.sample + ((mediaUs - a.mediaUs) * CLIP_RATE / 1_000_000.0).roundToLong()
    }

    private fun dropOldAnchors() {
        val first = firstAvailable()
        // Keep the last anchor at or before the first held sample, so the media time of the oldest audio is known.
        while (anchors.size > 1 && anchors.elementAt(1).sample <= first) anchors.removeFirst()
    }

    private companion object {
        const val MAX_ANCHORS = 20_000
    }
}

/// The last media position the audio sink reported, brought forward to now. The sink reports about every render
/// cycle while playing; between reports, and from a press, the position moves at wall-clock times the speed.
class HeardClock {
    private var positionUs = NONE
    private var atMs = 0L

    @Synchronized
    fun note(mediaUs: Long, nowMs: Long) {
        positionUs = mediaUs
        atMs = nowMs
    }

    @Synchronized
    fun reset() {
        positionUs = NONE
    }

    /// The media time being heard at [nowMs], or null if the sink has not said since the last reset.
    @Synchronized
    fun now(nowMs: Long, playing: Boolean, speed: Float): Long? {
        if (positionUs == NONE) return null
        if (!playing) return positionUs
        return positionUs + ((nowMs - atMs).coerceAtLeast(0) * 1000L * speed).toLong()
    }

    private companion object {
        const val NONE = Long.MIN_VALUE
    }
}

/// One clip being captured: the audio from [startSample] to [endSample], copied out of the ring as it arrives.
///
/// It never needs the ring to hold the whole window, only to be read at least every few minutes, which the
/// engine's half-second ticker does.
class ClipCapture(
    val uuid: String,
    val startSample: Long,
    val pressSample: Long,
    val endSample: Long,
    private val epoch: Int,
    val wantedBeforeSeconds: Double,
) {
    private val pcm = ShortArrayBuilder(((endSample - startSample).coerceAtLeast(16)).toInt())
    private var cursor = startSample

    /// Why it finished: "complete", "paused", "seek" (the ring was cleared), "gap" (the ring dropped samples
    /// before they were read) or "ended" (playback stopped).
    var reason: String? = null
        private set

    val finished: Boolean get() = reason != null

    val haveBeforeSeconds: Double get() = (min(cursor, pressSample) - startSample).coerceAtLeast(0).toDouble() / CLIP_RATE

    fun samples(): ShortArray = pcm.toArray()

    /// Copies what has arrived since the last call. Does nothing once finished.
    fun drain(ring: PcmRing) {
        if (finished) return
        if (ring.epoch != epoch) {
            reason = "seek"
            return
        }
        if (cursor < ring.firstAvailable()) {
            reason = "gap"
            return
        }
        val chunk = ring.read(cursor, endSample)
        if (chunk.isNotEmpty()) {
            pcm.addAll(chunk)
            cursor += chunk.size
        }
        if (cursor >= endSample) reason = "complete"
    }

    /// [playing] is false when the person has paused: a pause after the press ends the clip with what it has.
    fun update(ring: PcmRing, playing: Boolean) {
        drain(ring)
        if (!finished && !playing && cursor >= pressSample) {
            // Take what the sink had already been handed, then stop.
            drain(ring)
            if (!finished) reason = "paused"
        }
    }

    fun end(why: String) {
        if (!finished) reason = why
    }
}

/// Splits a book-time window over its audio files: which files, and the span inside each (microseconds from the
/// file's start).
class TrackSpan(val index: Int, val fromUs: Long, val toUs: Long)

object TrackRanges {
    /// [offsets] and [durations] are the files' start in the book and length, in seconds, in book order.
    fun overlap(offsets: List<Double>, durations: List<Double>, startSec: Double, endSec: Double): List<TrackSpan> {
        val out = ArrayList<TrackSpan>()
        for (i in offsets.indices) {
            val s = offsets[i]
            val e = s + durations[i]
            val a = max(startSec, s)
            val b = min(endSec, e)
            if (b > a) out.add(TrackSpan(i, ((a - s) * 1_000_000).toLong(), ((b - s) * 1_000_000).toLong()))
        }
        return out
    }
}

/// A language as ABS stores it (free text, a two- or three-letter code) as the BCP-47 tag a recogniser wants.
object LanguageTag {
    private val names = mapOf(
        "english" to "en-US", "german" to "de-DE", "deutsch" to "de-DE", "french" to "fr-FR", "spanish" to "es-ES",
        "italian" to "it-IT", "portuguese" to "pt-PT", "dutch" to "nl-NL", "russian" to "ru-RU", "hindi" to "hi-IN",
        "bengali" to "bn-IN", "bangla" to "bn-IN", "japanese" to "ja-JP", "chinese" to "zh-CN", "korean" to "ko-KR",
        "arabic" to "ar-SA", "turkish" to "tr-TR", "polish" to "pl-PL", "swedish" to "sv-SE",
    )
    private val three = mapOf(
        "eng" to "en-US", "deu" to "de-DE", "ger" to "de-DE", "fra" to "fr-FR", "fre" to "fr-FR", "spa" to "es-ES",
        "ita" to "it-IT", "por" to "pt-PT", "nld" to "nl-NL", "dut" to "nl-NL", "rus" to "ru-RU", "hin" to "hi-IN",
        "ben" to "bn-IN", "jpn" to "ja-JP", "zho" to "zh-CN", "chi" to "zh-CN", "kor" to "ko-KR",
    )

    fun of(language: String?): String {
        val t = language?.trim()?.lowercase().orEmpty()
        if (t.isEmpty()) return "en-US"
        names[t]?.let { return it }
        three[t]?.let { return it }
        val m = Regex("^([a-z]{2})(?:[-_]([a-z]{2}))?$").matchEntire(t)
        if (m != null) {
            val region = m.groupValues[2]
            return if (region.isNotEmpty()) "${m.groupValues[1]}-${region.uppercase()}" else defaultRegion(m.groupValues[1])
        }
        return "en-US"
    }

    private fun defaultRegion(lang: String): String = names.values.firstOrNull { it.startsWith("$lang-") } ?: lang
}

/// The title put on the ABS bookmark: the first words of the transcript.
object TitleExcerpt {
    const val MAX = 60

    fun of(text: String): String {
        val t = text.replace(Regex("\\s+"), " ").trim()
        if (t.length <= MAX) return t
        val cut = t.lastIndexOf(' ', MAX)
        val end = if (cut >= MAX / 2) cut else MAX
        return t.substring(0, end).trimEnd(',', ';', ':', '-', ' ') + "…"
    }
}

/// When a played stretch of a clip is over. The player's position says so, not a timer of the stretch's length set going
/// with `start()`: sound begins a while after `start()` is called, and such a timer cut the last sound off (#435).
object ClipStop {
    /// The longest wait between two looks at the position.
    private const val LOOK_MS = 50L

    /// How long past its own length a stretch may take before it is stopped anyway, should the position never arrive.
    const val GRACE_MS = 3000L

    /// How long to wait before looking again, or null to stop now. [positionMs] is where the player is and [endMs] where
    /// the stretch ends, both in the clip; [waitedMs] has passed since it was started and [lengthMs] is how long it is.
    fun nextLook(positionMs: Int, endMs: Int, waitedMs: Long, lengthMs: Long): Long? {
        if (positionMs >= endMs || waitedMs >= lengthMs + GRACE_MS) return null
        return (endMs - positionMs).toLong().coerceIn(10L, LOOK_MS)
    }
}
