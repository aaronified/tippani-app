package io.github.aaronified.tippani.listen.widget

import io.github.aaronified.tippani.listen.LastBook

/// The pure parts of the widgets: what the lines say, what a tap does, how often
/// the widget may redraw. No Android types, so a JVM test covers them.

object WidgetText {
    const val MAX_TITLE = 60
    const val MAX_SUBTITLE = 60
    const val MAX_LAST = 110
    private const val SEPARATOR = " · "

    /// [s] cut to [max] characters, with an ellipsis when it was cut. Never splits a surrogate pair.
    fun truncate(s: String, max: Int): String {
        val t = s.trim()
        if (t.length <= max) return t
        var end = (max - 1).coerceAtLeast(0)
        if (end > 0 && Character.isHighSurrogate(t[end - 1])) end--
        return t.substring(0, end).trimEnd() + "…"
    }

    /// "Chapter title · Author", with whichever part is blank left out.
    fun subtitle(chapterTitle: String?, author: String?): String {
        val parts = listOfNotNull(chapterTitle?.trim()?.ifEmpty { null }, author?.trim()?.ifEmpty { null })
        return truncate(parts.joinToString(SEPARATOR), MAX_SUBTITLE)
    }

    /// The Bookmark widget's last line: "3:42:10 · Chapter 14", then the words said there when the clip has been
    /// turned into words. Blank when there is no bookmark.
    fun lastBookmark(positionSeconds: Int?, chapterTitle: String?, words: String?): String {
        if (positionSeconds == null) return ""
        val where = listOfNotNull(clock(positionSeconds), chapterTitle?.trim()?.ifEmpty { null }).joinToString(SEPARATOR)
        val said = words?.trim()?.replace(Regex("\\s+"), " ")?.ifEmpty { null } ?: return truncate(where, MAX_SUBTITLE)
        return truncate("$where: \u201C$said\u201D", MAX_LAST)
    }

    /// The time of a bookmark for the confirmation: "4:07" or "1:02:03".
    fun clock(seconds: Int): String {
        val s = seconds.coerceAtLeast(0)
        val h = s / 3600
        val m = s % 3600 / 60
        val sec = s % 60
        return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
    }
}

/// What the now playing widget shows.
enum class WidgetKind {
    /// A book is loaded in the service.
    BOOK,

    /// Nothing is loaded; the last book is shown with Play.
    LAST_BOOK,

    /// Signed in, nothing to show.
    NOTHING,

    /// No account.
    SIGNED_OUT,
}

data class WidgetState(
    val kind: WidgetKind,
    val itemId: String? = null,
    val title: String = "",
    val subtitle: String = "",
    val coverUrl: String? = null,
    val playing: Boolean = false,
    val bookmarked: Boolean = false,
)

object WidgetStateFactory {
    /// [snapshot] is the engine's snapshot (null when the service is not running or has no book), [last] the
    /// book kept in the native store, [signedIn] whether an account is set. Local data only.
    fun from(snapshot: Map<String, Any?>?, last: LastBook?, signedIn: Boolean): WidgetState {
        if (snapshot != null) {
            val chapters = snapshot["chapters"] as? List<*> ?: emptyList<Any?>()
            val index = (snapshot["chapterIndex"] as? Number)?.toInt() ?: -1
            val chapterTitle = if (index in chapters.indices) (chapters[index] as? Map<*, *>)?.get("title") as? String else null
            return WidgetState(
                kind = WidgetKind.BOOK,
                itemId = snapshot["itemId"] as? String,
                title = WidgetText.truncate(snapshot["title"] as? String ?: "", WidgetText.MAX_TITLE),
                subtitle = WidgetText.subtitle(chapterTitle, snapshot["author"] as? String),
                coverUrl = (snapshot["coverUrl"] as? String)?.ifEmpty { null },
                playing = snapshot["playing"] == true || snapshot["buffering"] == true,
                bookmarked = snapshot["bookmarkedNow"] == true,
            )
        }
        if (!signedIn) return WidgetState(WidgetKind.SIGNED_OUT)
        if (last != null) {
            return WidgetState(
                kind = WidgetKind.LAST_BOOK,
                itemId = last.itemId,
                title = WidgetText.truncate(last.title, WidgetText.MAX_TITLE),
                subtitle = WidgetText.subtitle(null, last.author),
                coverUrl = last.coverUrl?.ifEmpty { null },
            )
        }
        return WidgetState(WidgetKind.NOTHING)
    }
}

/// The four things a button can ask for. [wire] is the intent action.
enum class WidgetAction(val wire: String) {
    PLAY_PAUSE("io.github.aaronified.tippani.listen.widget.PLAY_PAUSE"),
    JUMP_BACK("io.github.aaronified.tippani.listen.widget.JUMP_BACK"),
    JUMP_FORWARD("io.github.aaronified.tippani.listen.widget.JUMP_FORWARD"),
    BOOKMARK("io.github.aaronified.tippani.listen.widget.BOOKMARK"),
    ;

    companion object {
        fun fromWire(s: String?): WidgetAction? = entries.firstOrNull { it.wire == s }
    }
}

/// The engine, as far as a widget button needs it. [io.github.aaronified.tippani.listen.ListenEngine] is
/// wrapped in [EngineAdapter]; a test passes a fake.
interface WidgetEngine {
    fun isLoaded(): Boolean

    /// Brings the last book back, paused. False when there is none.
    fun restoreLast(): Boolean
    fun isPlaying(): Boolean
    fun play()
    fun pause()
    fun jumpBack()
    fun jumpForward()

    /// Writes the bookmark at the current second (queued when offline). [done] gets the second, or null when
    /// no book is loaded.
    fun bookmark(done: (Int?) -> Unit)
}

/// What came of a tap, for the receiver to show.
sealed class ActionOutcome {
    object Done : ActionOutcome()

    /// Nothing could be played or restored: open the app.
    object OpenApp : ActionOutcome()

    /// A bookmark was asked for with nothing loaded.
    object NothingPlaying : ActionOutcome()
    data class Bookmarked(val seconds: Int) : ActionOutcome()
}

/// Maps an action to engine calls.
class ActionRouter(private val engine: WidgetEngine) {
    fun route(action: WidgetAction, report: (ActionOutcome) -> Unit) {
        when (action) {
            WidgetAction.PLAY_PAUSE -> {
                if (!ensureLoaded()) return report(ActionOutcome.OpenApp)
                if (engine.isPlaying()) engine.pause() else engine.play()
                report(ActionOutcome.Done)
            }
            WidgetAction.JUMP_BACK -> {
                if (!ensureLoaded()) return report(ActionOutcome.OpenApp)
                engine.jumpBack()
                report(ActionOutcome.Done)
            }
            WidgetAction.JUMP_FORWARD -> {
                if (!ensureLoaded()) return report(ActionOutcome.OpenApp)
                engine.jumpForward()
                report(ActionOutcome.Done)
            }
            WidgetAction.BOOKMARK -> {
                if (!engine.isLoaded()) return report(ActionOutcome.NothingPlaying)
                engine.bookmark { t -> report(if (t == null) ActionOutcome.NothingPlaying else ActionOutcome.Bookmarked(t)) }
            }
        }
    }

    private fun ensureLoaded() = engine.isLoaded() || engine.restoreLast()
}

/// At most one redraw per [minIntervalMs]. [delayUntilAllowed] returns 0 and counts the redraw when one is
/// allowed now, else how long to wait.
class UpdateThrottle(private val minIntervalMs: Long = 1000, private val clock: () -> Long) {
    private var last = Long.MIN_VALUE

    fun delayUntilAllowed(): Long {
        val now = clock()
        if (last == Long.MIN_VALUE || now - last >= minIntervalMs || now < last) {
            last = now
            return 0
        }
        return minIntervalMs - (now - last)
    }
}

/// The cover bitmap's size, so a RemoteViews never nears the 1 MB binder limit.
object CoverSizing {
    const val MAX_SIDE_PX = 256

    /// The largest bytes one cover takes as ARGB_8888.
    const val MAX_BYTES = MAX_SIDE_PX * MAX_SIDE_PX * 4

    /// A power-of-two sample size that leaves the larger side at least [MAX_SIDE_PX].
    fun sampleSize(width: Int, height: Int): Int {
        var s = 1
        val side = maxOf(width, height)
        while (side / (s * 2) >= MAX_SIDE_PX) s *= 2
        return s
    }

    /// The size to scale to: the larger side at most [MAX_SIDE_PX], the shape kept.
    fun fit(width: Int, height: Int): Pair<Int, Int> {
        if (width <= 0 || height <= 0) return MAX_SIDE_PX to MAX_SIDE_PX
        val side = maxOf(width, height)
        if (side <= MAX_SIDE_PX) return width to height
        val f = MAX_SIDE_PX.toDouble() / side
        return maxOf(1, Math.round(width * f).toInt()) to maxOf(1, Math.round(height * f).toInt())
    }
}
