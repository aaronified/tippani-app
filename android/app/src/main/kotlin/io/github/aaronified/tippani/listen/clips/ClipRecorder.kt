package io.github.aaronified.tippani.listen.clips

/// What a finished capture hands on: the audio and how complete it is. May be called from the playback thread
/// (a seek), so the receiver must hop to its own thread before doing real work.
class FinishedClip(
    val uuid: String,
    val pcm: ShortArray,
    val reason: String,
    val haveBeforeSeconds: Double,
    val wantedBeforeSeconds: Double,
)

fun interface ClipSink {
    fun finished(clip: FinishedClip)
}

/// Starts and finishes captures against the ring. One per player.
///
/// A press maps to a ring position from the media time of the buffers (see [PcmRing.anchor]) and the sink's
/// reported position ([HeardClock]), never from the wall clock alone. The engine calls [poll] from its
/// half-second ticker and on a pause, and [finishAll] when playback stops or the book changes.
class ClipRecorder(
    private val ring: PcmRing,
    private val heard: HeardClock,
    private val sink: ClipSink,
    private val nowMs: () -> Long,
) {
    private val open = ArrayList<ClipCapture>()

    init {
        // A seek clears the ring: take what is still unread first, then end the captures.
        ring.beforeClear = { onFlush() }
    }

    /// Begins capturing for [uuid]. False when the ring has nothing yet (no audio since the player started or
    /// since a seek), in which case the caller falls back to the downloaded file.
    @Synchronized
    fun begin(
        uuid: String,
        beforeSeconds: Int,
        afterSeconds: Int,
        positionSeconds: Double,
        playing: Boolean,
        speed: Float,
    ): Boolean {
        if (open.any { it.uuid == uuid }) return true
        if (ring.isEmpty()) return false
        val written = ring.written
        val heardUs = heard.now(nowMs(), playing, speed)
        val mapped = heardUs?.let { ring.sampleFor(it) }
        // With no media time to go by, assume the sink is about half a second behind the tap.
        val press = (mapped ?: (written - WindowMath.secondsToSamples(FALLBACK_LATENCY_S))).coerceIn(ring.firstAvailable(), written)
        val c = ClipCapture(
            uuid = uuid,
            startSample = WindowMath.startSample(press, beforeSeconds, ring.firstAvailable()),
            pressSample = press,
            endSample = WindowMath.endSample(press, afterSeconds),
            epoch = ring.epoch,
            wantedBeforeSeconds = WindowMath.wantedBefore(beforeSeconds, positionSeconds),
        )
        c.update(ring, playing)
        if (c.finished) deliver(c) else open.add(c)
        return true
    }

    @Synchronized
    fun isCapturing(uuid: String): Boolean = open.any { it.uuid == uuid }

    @Synchronized
    fun cancel(uuid: String) {
        open.removeAll { it.uuid == uuid }
    }

    /// [playing] is whether the person has the book playing (not paused).
    @Synchronized
    fun poll(playing: Boolean) {
        if (open.isEmpty()) return
        val it = open.iterator()
        while (it.hasNext()) {
            val c = it.next()
            c.update(ring, playing)
            if (c.finished) {
                it.remove()
                deliver(c)
            }
        }
    }

    /// Playback stopped or the book changed: end every capture with what it has.
    @Synchronized
    fun finishAll(why: String = "ended") {
        for (c in open) {
            c.drain(ring)
            c.end(why)
            deliver(c)
        }
        open.clear()
    }

    private fun onFlush() {
        synchronized(this) {
            for (c in open) {
                c.drain(ring)
                c.end("seek")
                deliver(c)
            }
            open.clear()
        }
    }

    private fun deliver(c: ClipCapture) {
        sink.finished(FinishedClip(c.uuid, c.samples(), c.reason ?: "ended", c.haveBeforeSeconds, c.wantedBeforeSeconds))
    }

    private companion object {
        const val FALLBACK_LATENCY_S = 0.5
    }
}
