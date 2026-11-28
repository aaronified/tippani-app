package io.github.aaronified.tippani.listen.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import io.github.aaronified.tippani.MainActivity
import io.github.aaronified.tippani.R
import io.github.aaronified.tippani.listen.ListenEngine
import io.github.aaronified.tippani.listen.ListenHub

/// The now playing widget. It draws from local data, so it works with the app closed.
class NowPlayingWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetUpdater.refresh(context)
    }

    /// A resize can cross the breakpoint between the wide and the compact layout.
    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        WidgetUpdater.refresh(context)
    }
}

/// The 1x1 bookmark widget.
class BookmarkWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetUpdater.refresh(context)
    }
}

/// Wraps the engine as a [WidgetEngine]. Bookmarks go through [ListenEngine.addBookmark], the same call as
/// the Android Auto Bookmark action: the row is written first, so it is kept offline, and a second press in
/// the same second replaces the first.
class EngineAdapter(private val engine: ListenEngine) : WidgetEngine {
    override fun isLoaded() = engine.loaded() != null
    override fun restoreLast() = engine.restoreLast()
    override fun isPlaying() = engine.exo.playWhenReady
    override fun play() = engine.resume()
    override fun pause() = engine.pause()
    override fun jumpBack() = engine.jumpBack()
    override fun jumpForward() = engine.jumpForward()
    override fun bookmark(done: (Int?) -> Unit) {
        engine.addBookmark(null) { r -> done((r?.get("time") as? Number)?.toInt()) }
    }
}

/// Receives the buttons' broadcasts. Not exported: only this app's own pending intents reach it.
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = WidgetAction.fromWire(intent.action) ?: return
        handle(context.applicationContext, action)
    }

    private fun handle(app: Context, action: WidgetAction) {
        // A bookmark never starts the service: with none running nothing is playing.
        if (action == WidgetAction.BOOKMARK && !ListenHub.isRunning()) {
            toast(app, app.getString(R.string.widget_nothing_to_bookmark))
            return
        }
        try {
            // A widget tap lets the app start its service from the background (Android 12 and later); if the
            // system refuses anyway, the app opens instead.
            ListenHub.withEngine(app) { engine ->
                ActionRouter(EngineAdapter(engine)).route(action) { outcome -> report(app, outcome) }
            }
        } catch (e: Exception) {
            openApp(app)
        }
    }

    private fun report(app: Context, outcome: ActionOutcome) {
        when (outcome) {
            ActionOutcome.Done -> WidgetUpdater.refresh(app)
            ActionOutcome.OpenApp -> openApp(app)
            ActionOutcome.NothingPlaying -> toast(app, app.getString(R.string.widget_nothing_to_bookmark))
            is ActionOutcome.Bookmarked -> {
                toast(app, app.getString(R.string.widget_bookmarked_at, WidgetText.clock(outcome.seconds)))
                WidgetUpdater.confirmBookmark(app)
            }
        }
    }

    private fun toast(app: Context, text: String) {
        Toast.makeText(app, text, Toast.LENGTH_SHORT).show()
    }

    private fun openApp(app: Context) {
        try {
            app.startActivity(Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            // Nothing more to try: the system blocks a launch from the background.
        }
    }
}
