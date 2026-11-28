package io.github.aaronified.tippani.listen.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import io.github.aaronified.tippani.MainActivity
import io.github.aaronified.tippani.R
import io.github.aaronified.tippani.listen.ListenGraph
import io.github.aaronified.tippani.listen.ListenHub

/// Draws both widgets. Main thread only: it reads the engine's snapshot, and the callers (the service's emit
/// hook, the providers, the action receiver) already run there. Nothing here polls: a redraw happens when the
/// engine's state changes, when Android asks, or when a cover has loaded. Redraws are at most one a second;
/// one that comes sooner is held for the rest of that second and then drawn once (a single wait, not a retry).
object WidgetUpdater {
    private const val DEFAULT_WIDTH_DP = 250
    private const val DEFAULT_HEIGHT_DP = 110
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
        val cover = if (nowPlayingIds.isEmpty()) null else WidgetCovers.get(context, state.coverUrl) { refresh(context) }
        for (id in nowPlayingIds) {
            val o = mgr.getAppWidgetOptions(id)
            val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0).takeIf { it > 0 } ?: DEFAULT_WIDTH_DP
            val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0).takeIf { it > 0 } ?: DEFAULT_HEIGHT_DP
            val layout = WidgetSizing.layoutFor(w, h)
            try {
                mgr.updateAppWidget(id, nowPlaying(context, state, layout, cover))
            } catch (e: RuntimeException) {
                // Too large for the binder, or the host went away: draw once more with no cover.
                try {
                    mgr.updateAppWidget(id, nowPlaying(context, state, layout, null))
                } catch (e2: RuntimeException) {
                    // The next change draws again.
                }
            }
        }
        for (id in bookmarkIds) {
            try {
                mgr.updateAppWidget(id, bookmark(context))
            } catch (e: RuntimeException) {
                // The next change draws again.
            }
        }
    }

    private fun nowPlaying(context: Context, state: WidgetState, layout: WidgetLayout, cover: android.graphics.Bitmap?): RemoteViews {
        val rv = RemoteViews(
            context.packageName,
            if (layout == WidgetLayout.WIDE) R.layout.widget_now_playing else R.layout.widget_now_playing_compact,
        )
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
            rv.setImageViewResource(R.id.widget_cover, R.drawable.ic_widget_book)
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
        return rv
    }

    private fun bookmark(context: Context): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.widget_bookmark)
        rv.setImageViewResource(
            R.id.widget_bookmark_button,
            if (confirming()) R.drawable.ic_widget_bookmark_filled else R.drawable.ic_widget_bookmark,
        )
        rv.setContentDescription(R.id.widget_bookmark_button, context.getString(R.string.listen_bookmark))
        rv.setOnClickPendingIntent(R.id.widget_bookmark_button, actionIntent(context, WidgetAction.BOOKMARK))
        return rv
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
