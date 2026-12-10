package io.github.aaronified.tippani.listen.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import io.github.aaronified.tippani.MainActivity
import io.github.aaronified.tippani.R
import io.github.aaronified.tippani.listen.JumpIcons
import io.github.aaronified.tippani.listen.Posters
import io.github.aaronified.tippani.listen.ListenGraph
import io.github.aaronified.tippani.listen.ListenHub
import io.github.aaronified.tippani.listen.clips.ClipGraph

/// Draws both widgets. Main thread only: it reads the engine's snapshot, and the callers (the service's emit
/// hook, the providers, the action receiver) already run there. Nothing here polls: a redraw happens when the
/// engine's state changes, when Android asks, or when a cover has loaded. Redraws are at most one a second;
/// one that comes sooner is held for the rest of that second and then drawn once (a single wait, not a retry).
object WidgetUpdater {
    private const val CONFIRM_MS = 2000L

    private val main = Handler(Looper.getMainLooper())
    private val throttle = UpdateThrottle(1000) { SystemClock.elapsedRealtime() }
    private var waiting = false
    private var lastState: WidgetState? = null
    private var confirmUntil = 0L

    /// Redraw both widgets (throttled).
    fun refresh(context: Context) {
        val wait = throttle.delayUntilAllowed()
        if (wait == 0L) {
            renderNow(context.applicationContext)
        } else if (!waiting) {
            waiting = true
            val app = context.applicationContext
            main.postDelayed({
                waiting = false
                refresh(app)
            }, wait)
        }
    }

    /// The hook for the engine's emitter, which fires on every change and every second of playback. Only a
    /// change in what the widget shows draws.
    fun onSnapshot(context: Context, snapshot: Map<String, Any?>) {
        if (WidgetStateFactory.from(snapshot, null, true) == lastState) return
        refresh(context)
    }

    /// The bookmark was made: the icons show a filled bookmark for about two seconds.
    fun confirmBookmark(context: Context) {
        val app = context.applicationContext
        confirmUntil = SystemClock.elapsedRealtime() + CONFIRM_MS
        renderNow(app)
        main.postDelayed({ renderNow(app) }, CONFIRM_MS + 50)
    }

    private fun confirming() = SystemClock.elapsedRealtime() < confirmUntil

    private fun renderNow(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        val nowPlayingIds = mgr.getAppWidgetIds(ComponentName(context, NowPlayingWidgetProvider::class.java))
        val bookmarkIds = mgr.getAppWidgetIds(ComponentName(context, BookmarkWidgetProvider::class.java))
        if (nowPlayingIds.isEmpty() && bookmarkIds.isEmpty()) return
        val store = ListenGraph.store(context)
        val state = WidgetStateFactory.from(ListenHub.snapshot(), store.lastBook, store.account != null)
        lastState = state
        val mono = store.settings.widgetMonochrome
        // A downloaded book's poster is on the phone and needs no network or sign-in; the book's own address may need both.
        val poster = state.itemId?.let { Posters.uri(context, it) }
        val cover = if (nowPlayingIds.isEmpty() && bookmarkIds.isEmpty()) null else WidgetCovers.get(context, poster ?: state.coverUrl) { refresh(context) }
        for (id in nowPlayingIds) {
            try {
                mgr.updateAppWidget(id, nowPlaying(context, state, cover, mono))
            } catch (e: RuntimeException) {
                // Too large for the binder, or the host went away: draw once more with no cover.
                try {
                    mgr.updateAppWidget(id, nowPlaying(context, state, null, mono))
                } catch (e2: RuntimeException) {
                    // The next change draws again.
                }
            }
        }
        for (id in bookmarkIds) {
            try {
                mgr.updateAppWidget(id, bookmark(context, state, cover, mono))
            } catch (e: RuntimeException) {
                // The next change draws again.
            }
        }
    }

    private fun nowPlaying(context: Context, state: WidgetState, cover: android.graphics.Bitmap?, mono: Boolean): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_now_playing)
        val title: String
        val subtitle: String
        when (state.kind) {
            WidgetKind.SIGNED_OUT -> {
                title = context.getString(R.string.widget_sign_in)
                subtitle = ""
            }
            WidgetKind.NOTHING -> {
                title = context.getString(R.string.widget_nothing_playing)
                subtitle = context.getString(R.string.widget_pick_a_book)
            }
            else -> {
                title = state.title
                subtitle = state.subtitle
            }
        }
        rv.setTextViewText(R.id.widget_title, title)
        rv.setTextViewText(R.id.widget_subtitle, subtitle)
        rv.setViewVisibility(R.id.widget_subtitle, if (subtitle.isEmpty()) View.GONE else View.VISIBLE)
        if (cover != null && (state.kind == WidgetKind.BOOK || state.kind == WidgetKind.LAST_BOOK)) {
            rv.setImageViewBitmap(R.id.widget_cover, cover)
        } else {
            rv.setImageViewResource(R.id.widget_cover, R.mipmap.ic_launcher)
        }
        val hasBook = state.kind == WidgetKind.BOOK || state.kind == WidgetKind.LAST_BOOK
        rv.setViewVisibility(R.id.widget_play, if (hasBook) View.VISIBLE else View.GONE)
        val extras = if (state.kind == WidgetKind.BOOK) View.VISIBLE else View.GONE
        rv.setViewVisibility(R.id.widget_back, extras)
        rv.setViewVisibility(R.id.widget_forward, extras)
        rv.setViewVisibility(R.id.widget_bookmark, extras)
        rv.setImageViewResource(R.id.widget_play, if (state.playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play)
        rv.setContentDescription(R.id.widget_play, context.getString(if (state.playing) R.string.widget_pause else R.string.widget_play))
        rv.setImageViewResource(
            R.id.widget_bookmark,
            if (state.bookmarked || confirming()) R.drawable.ic_widget_bookmark_filled else R.drawable.ic_widget_bookmark,
        )
        rv.setContentDescription(R.id.widget_bookmark, context.getString(R.string.listen_bookmark))
        // the ring shows the length of the jump the reader set, so it follows the setting
        val jumps = ListenGraph.store(context).settings
        rv.setImageViewResource(R.id.widget_back, JumpIcons.widgetBack(jumps.jumpBackSeconds))
        rv.setImageViewResource(R.id.widget_forward, JumpIcons.widgetForward(jumps.jumpForwardSeconds))
        rv.setContentDescription(R.id.widget_back, context.getString(R.string.widget_jump_back))
        rv.setContentDescription(R.id.widget_forward, context.getString(R.string.widget_jump_forward))
        rv.setOnClickPendingIntent(R.id.widget_play, actionIntent(context, WidgetAction.PLAY_PAUSE))
        rv.setOnClickPendingIntent(R.id.widget_back, actionIntent(context, WidgetAction.JUMP_BACK))
        rv.setOnClickPendingIntent(R.id.widget_forward, actionIntent(context, WidgetAction.JUMP_FORWARD))
        rv.setOnClickPendingIntent(R.id.widget_bookmark, actionIntent(context, WidgetAction.BOOKMARK))
        val open = openAppIntent(context)
        rv.setOnClickPendingIntent(R.id.widget_root, open)
        rv.setOnClickPendingIntent(R.id.widget_cover, open)
        rv.setOnClickPendingIntent(R.id.widget_text, open)
        rv.setOnClickPendingIntent(R.id.widget_corner, open)
        style(
            context, rv, mono, R.id.widget_root,
            texts = listOf(R.id.widget_title, R.id.widget_subtitle),
            icons = listOf(R.id.widget_back, R.id.widget_play, R.id.widget_forward, R.id.widget_bookmark, R.id.widget_corner),
        )
        return rv
    }

    /// The 4x2 bookmark widget: the book, one big button, and the last bookmark made (from the local store, so it
    /// shows with the app closed).
    private fun bookmark(context: Context, state: WidgetState, cover: android.graphics.Bitmap?, mono: Boolean): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_bookmark)
        val hasBook = state.kind == WidgetKind.BOOK || state.kind == WidgetKind.LAST_BOOK
        val title = when (state.kind) {
            WidgetKind.SIGNED_OUT -> context.getString(R.string.widget_sign_in)
            WidgetKind.NOTHING -> context.getString(R.string.widget_nothing_playing)
            else -> state.title
        }
        rv.setTextViewText(R.id.widget_bm_title, title)
        val subtitle = if (state.kind == WidgetKind.NOTHING) context.getString(R.string.widget_pick_a_book) else if (hasBook) state.subtitle else ""
        rv.setTextViewText(R.id.widget_bm_subtitle, subtitle)
        rv.setViewVisibility(R.id.widget_bm_subtitle, if (subtitle.isEmpty()) View.GONE else View.VISIBLE)
        if (cover != null && hasBook) rv.setImageViewBitmap(R.id.widget_bm_cover, cover) else rv.setImageViewResource(R.id.widget_bm_cover, R.mipmap.ic_launcher)
        rv.setImageViewResource(
            R.id.widget_bm_button_icon,
            if (state.bookmarked || confirming()) R.drawable.ic_widget_bookmark_filled else R.drawable.ic_widget_bookmark,
        )
        val last = lastBookmark(context)
        rv.setTextViewText(R.id.widget_bm_last, last)
        rv.setViewVisibility(R.id.widget_bm_last, if (last.isEmpty()) View.INVISIBLE else View.VISIBLE)
        rv.setContentDescription(R.id.widget_bm_button, context.getString(R.string.listen_bookmark))
        rv.setOnClickPendingIntent(R.id.widget_bm_button, actionIntent(context, WidgetAction.BOOKMARK))
        val open = openAppIntent(context)
        rv.setOnClickPendingIntent(R.id.widget_bm_root, open)
        rv.setOnClickPendingIntent(R.id.widget_bm_cover, open)
        rv.setOnClickPendingIntent(R.id.widget_bm_text, open)
        rv.setOnClickPendingIntent(R.id.widget_bm_corner, open)
        style(
            context, rv, mono, R.id.widget_bm_root,
            texts = listOf(R.id.widget_bm_title, R.id.widget_bm_subtitle, R.id.widget_bm_button_label, R.id.widget_bm_last),
            icons = listOf(R.id.widget_bm_button_icon, R.id.widget_bm_corner),
        )
        return rv
    }

    /// "3:42:10 · Chapter 14: “words”" for the newest bookmark on this phone, or blank.
    private fun lastBookmark(context: Context): String {
        val newest = try {
            ClipGraph.store(context).snapshot().maxByOrNull { (it["createdAt"] as? Number)?.toLong() ?: 0L }
        } catch (e: RuntimeException) {
            null
        } ?: return ""
        return WidgetText.lastBookmark(
            (newest["positionSeconds"] as? Number)?.toInt(),
            newest["chapterTitle"] as? String,
            newest["transcript"] as? String,
        )
    }

    /// The two looks, for both widgets: an accent block with dark (or, in the dark theme, light) marks, or no
    /// background and white marks that carry a faint shadow so they read on any wallpaper. The cover is never
    /// tinted. The marks' colour is set here, not in the layouts, so both looks use one path.
    private fun style(context: Context, rv: RemoteViews, mono: Boolean, root: Int, texts: List<Int>, icons: List<Int>) {
        val ink = if (mono) Color.WHITE else context.getColor(R.color.widget_strip_on)
        rv.setInt(root, "setBackgroundResource", if (mono) R.drawable.widget_transparent else R.drawable.widget_strip_background)
        for (id in texts) rv.setTextColor(id, ink)
        for (id in icons) rv.setInt(id, "setColorFilter", ink)
    }

    /// An explicit, immutable broadcast to [WidgetActionReceiver].
    private fun actionIntent(context: Context, action: WidgetAction): PendingIntent {
        val i = Intent(context, WidgetActionReceiver::class.java).setAction(action.wire)
        return PendingIntent.getBroadcast(context, action.ordinal + 1, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun openAppIntent(context: Context): PendingIntent {
        val i = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(context, 0, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}
