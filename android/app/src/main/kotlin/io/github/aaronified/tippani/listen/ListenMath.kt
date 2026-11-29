package io.github.aaronified.tippani.listen

import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/// The playback speeds the speed button steps through, and the one its picture shows. Keep the list in step with
/// tool/gen_speed_icons.py, which draws one icon for each.
object SpeedSteps {
    val ALL = listOf(0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0)

    /// The slowest and the fastest the player goes, whoever asks (the app, the notification, a car).
    const val MIN = 0.5
    const val MAX = 2.0

    fun clamp(speed: Double): Double = speed.coerceIn(MIN, MAX)

    /// The step closest to [speed]: the picture for a speed that is not exactly one of them (the app's own speed
    /// control takes any value).
    fun nearest(speed: Double): Double = ALL.minByOrNull { kotlin.math.abs(it - speed) } ?: 1.0

    /// The step after [speed], going round to the first after the last.
    fun next(speed: Double): Double = ALL.firstOrNull { it > speed + 0.001 } ?: ALL.first()

    /// "1x", "1.25x", "0.5x": the speed as it is written, with no trailing zeros.
    fun label(speed: Double): String {
        val t = String.format(java.util.Locale.ROOT, "%.2f", speed).trimEnd('0').trimEnd('.')
        return t + "x"
    }
}

/// A chapter, in seconds from the start of the whole book.
data class Chapter(val title: String, val start: Double, val end: Double) {
    val length: Double get() = max(0.0, end - start)
}

/// The pure maths behind the chapter-wise player. No Android types, so it runs in a JVM test.
object ChapterMath {
    /// How close to a chapter's start "previous" still goes to the chapter before it (the official app's rule).
    const val PREVIOUS_WINDOW_SECONDS = 4.0

    /// Chapters for a book. A book with none is one chapter spanning the whole book; none is invented.
    fun effective(chapters: List<Chapter>, title: String, duration: Double): List<Chapter> =
        if (chapters.isEmpty()) listOf(Chapter(title, 0.0, duration)) else chapters

    /// Index of the chapter holding [position], or -1 for an empty list. A position before the first
    /// chapter belongs to the first; one after the last belongs to the last.
    fun indexAt(chapters: List<Chapter>, position: Double): Int {
        if (chapters.isEmpty()) return -1
        var found = 0
        for (i in chapters.indices) {
            if (chapters[i].start <= position) found = i else break
        }
        return found
    }

    /// Whole-book seconds for a chapter-relative [offset], clamped inside the chapter.
    fun toBook(chapter: Chapter, offset: Double): Double =
        chapter.start + clamp(offset, 0.0, chapter.length)

    fun clamp(v: Double, lo: Double, hi: Double): Double = min(max(v, lo), max(lo, hi))

    /// Where "previous chapter" goes: within [PREVIOUS_WINDOW_SECONDS] of a chapter's start the chapter
    /// before, otherwise the start of this one. At the first chapter it restarts it.
    fun previousTarget(chapters: List<Chapter>, position: Double): Double {
        val i = indexAt(chapters, position)
        if (i < 0) return 0.0
        val c = chapters[i]
        return if (position - c.start <= PREVIOUS_WINDOW_SECONDS && i > 0) chapters[i - 1].start else c.start
    }

    /// Where "next chapter" goes: the first chapter that starts after [position], or null at the last.
    fun nextTarget(chapters: List<Chapter>, position: Double): Double? =
        chapters.firstOrNull { it.start > position }?.start

    /// Chapter skip in a direction (1 or -1) as whole-book seconds, or null when there is nowhere to go.
    fun skipTarget(chapters: List<Chapter>, position: Double, direction: Int): Double? =
        if (direction >= 0) nextTarget(chapters, position) else previousTarget(chapters, position)
}

/// How far to step back when playback resumes after a pause (the official app's steps).
object AutoRewind {
    fun seconds(pausedMs: Long): Double = when {
        pausedMs < 10_000 -> 0.0
        pausedMs < 60_000 -> 3.0
        pausedMs < 5 * 60_000 -> 10.0
        pausedMs < 30 * 60_000 -> 20.0
        else -> 29.5
    }

    /// The position to resume from: [position] less the rewind, never before [chapterStart] and never
    /// below zero.
    fun resumeFrom(position: Double, pausedMs: Long, chapterStart: Double): Double =
        max(max(0.0, chapterStart), position - seconds(pausedMs)).coerceAtMost(position)
}

/// Sleep timer rules.
object SleepMath {
    const val FADE_SECONDS = 60.0
    const val MIN_VOLUME = 0.1f

    /// Volume for [remaining] seconds: 1.0 until the last minute, then down to 0.1 at zero.
    fun volume(remaining: Double, fadeDisabled: Boolean): Float {
        if (fadeDisabled || remaining >= FADE_SECONDS) return 1f
        val r = max(0.0, remaining)
        return (MIN_VOLUME + (1f - MIN_VOLUME) * (r / FADE_SECONDS)).toFloat()
    }

    /// The whole-book second where "end of chapter" stops: the end of the current chapter, or of the
    /// next when under 10 s of this one remain. Null when there is no chapter to end.
    fun endOfChapterTarget(chapters: List<Chapter>, position: Double): Double? {
        val i = ChapterMath.indexAt(chapters, position)
        if (i < 0) return null
        val here = chapters[i]
        return if (here.end - position < 10.0 && i + 1 < chapters.size) chapters[i + 1].end else here.end
    }

    /// New remaining seconds after "+/- 5 minutes" (never below zero).
    fun adjust(remainingSeconds: Int, deltaMinutes: Int): Int = max(0, remainingSeconds + deltaMinutes * 60)
}

/// Sync cadence and the failure counter.
object SyncRules {
    const val UNMETERED_MS = 15_000L
    const val METERED_MS = 60_000L
    const val FAILURES_BEFORE_ERROR = 2

    fun intervalMs(metered: Boolean): Long = if (metered) METERED_MS else UNMETERED_MS

    /// Under five seconds left: start from the top (the official app's rule).
    fun startPosition(requested: Double, duration: Double): Double =
        if (duration > 0 && duration - requested < 5.0) 0.0 else max(0.0, requested)
}

/// One-line text for a position in the whole book: "41% · 5 h 20 m left".
object Progress {
    fun percent(position: Double, duration: Double): Int =
        if (duration <= 0) 0 else floor(100.0 * position / duration).toInt().coerceIn(0, 100)

    /// "5 h 20 m" or "12 m" or "40 s".
    fun left(seconds: Double): String {
        val s = max(0, seconds.toInt())
        val h = s / 3600
        val m = (s % 3600) / 60
        return when {
            h > 0 -> "$h h $m m"
            m > 0 -> "$m m"
            else -> "$s s"
        }
    }
}
