package io.github.aaronified.tippani.listen

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.aaronified.tippani.listen.clips.ClipChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONObject

/// Where the channel meets the service. The service attaches its engine when it starts and detaches it when it
/// ends; a call that arrives with no engine starts the service and waits for it.
object ListenHub {
    private val main = Handler(Looper.getMainLooper())
    private var engine: ListenEngine? = null
    private val waiting = ArrayList<(ListenEngine) -> Unit>()
    private var sink: EventChannel.EventSink? = null

    fun attach(e: ListenEngine) {
        engine = e
        val todo = ArrayList(waiting)
        waiting.clear()
        todo.forEach { it(e) }
    }

    fun detach(e: ListenEngine) {
        if (engine === e) engine = null
    }

    fun setSink(s: EventChannel.EventSink?) {
        sink = s
    }

    /// Main thread only.
    fun emit(snapshot: Map<String, Any?>) {
        sink?.success(snapshot)
    }

    /// Runs [block] on the engine, starting the service first when it is not running.
    fun withEngine(context: Context, block: (ListenEngine) -> Unit) {
        val e = engine
        if (e != null) {
            block(e)
            return
        }
        waiting.add(block)
        try {
            ListenService.start(context)
        } catch (ex: Exception) {
            waiting.remove(block)
            throw ex
        }
    }

    fun isRunning(): Boolean = engine != null

    fun withEngineIfRunning(block: (ListenEngine) -> Unit) {
        engine?.let(block)
    }

    fun snapshot(): Map<String, Any?>? = engine?.snapshot()
}

/// The Flutter side of the native player.
///
/// MethodChannel `io.github.aaronified.tippani/listen` and EventChannel `io.github.aaronified.tippani/listen_state`.
/// The contract is written out in lib/listen/README.md. Nothing here logs an argument or a token.
object ListenChannel {
    const val METHODS = "io.github.aaronified.tippani/listen"
    const val STATE = "io.github.aaronified.tippani/listen_state"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    fun register(messenger: BinaryMessenger, context: Context) {
        val app = context.applicationContext
        EventChannel(messenger, STATE).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                ListenHub.setSink(events)
                ListenHub.snapshot()?.let { events?.success(it) }
            }

            override fun onCancel(arguments: Any?) {
                ListenHub.setSink(null)
            }
        })
        DownloadChannel.register(messenger, app)
        ClipChannel.register(messenger, app)
        MethodChannel(messenger, METHODS).setMethodCallHandler { call, result ->
            try {
                handle(app, call, result)
            } catch (e: Exception) {
                // The class name only: an argument may be a credential.
                result.error("listen_failed", e.javaClass.simpleName, null)
            }
        }
    }

    private fun handle(app: Context, call: MethodCall, result: MethodChannel.Result) {
        val store = ListenGraph.store(app)
        when (call.method) {
            "setAccount" -> {
                val account = call.argument<String>("account")
                if (account.isNullOrBlank()) return result.error("bad_args", "account is required", null)
                store.account = account
                result.success(true)
            }
            "refreshTokens" -> {
                val account = call.argument<String>("account")
                val stale = call.argument<String>("stale") ?: ""
                if (account.isNullOrBlank()) return result.error("bad_args", "account is required", null)
                val net = ListenGraph.netFor(app, account)
                scope.launch {
                    try {
                        val current = net.connection()
                        // Another caller already refreshed: hand back what is stored, no request.
                        if (current != null && current.tokens.access != stale) {
                            result.success(net.rawConnection())
                        } else {
                            net.refreshAfter(stale)
                            result.success(net.rawConnection())
                        }
                    } catch (e: AbsError) {
                        val code = if (e.failure == AbsFailure.UNAUTHORISED) "unauthorised" else "network"
                        result.error(code, code, null)
                    }
                }
            }
            "play" -> {
                val itemId = call.argument<String>("itemId")
                if (itemId.isNullOrBlank()) return result.error("bad_args", "itemId is required", null)
                val title = call.argument<String>("title") ?: ""
                val author = call.argument<String>("author") ?: ""
                val cover = call.argument<String>("coverUrl")
                val start = call.argument<Number>("startSeconds")?.toDouble()
                ListenHub.withEngine(app) { e ->
                    e.play(itemId, title, author, cover, start) { err ->
                        if (err == null) result.success(true) else result.error(err, err, null)
                    }
                }
            }
            "pause" -> engine(app, result) { it.pause() }
            "resume" -> ListenHub.withEngine(app) {
                // A service started by this call has no book yet: bring back the last one, paused, then play.
                if (it.loaded() == null) it.restoreLast()
                it.resume()
                result.success(true)
            }
            "stop" -> engine(app, result) { it.stop() }
            "seek" -> {
                val s = call.argument<Number>("seconds")?.toDouble() ?: return result.error("bad_args", "seconds", null)
                engine(app, result) { it.seek(s) }
            }
            "jump" -> {
                val s = call.argument<Number>("seconds")?.toDouble() ?: return result.error("bad_args", "seconds", null)
                engine(app, result) { it.jump(s) }
            }
            "skipChapter" -> {
                val d = call.argument<Number>("direction")?.toInt() ?: return result.error("bad_args", "direction", null)
                engine(app, result) { it.skipChapter(d) }
            }
            "setSpeed" -> {
                val s = call.argument<Number>("speed")?.toDouble() ?: return result.error("bad_args", "speed", null)
                engine(app, result) { it.setSpeed(s) }
            }
            "setSleepTimer" -> {
                val minutes = call.argument<Number>("minutes")?.toInt()
                val end = call.argument<Boolean>("endOfChapter") == true
                engine(app, result) { it.setSleepTimer(minutes, end) }
            }
            "adjustSleepTimer" -> {
                val d = call.argument<Number>("deltaMinutes")?.toInt() ?: return result.error("bad_args", "deltaMinutes", null)
                engine(app, result) { it.adjustSleepTimer(d) }
            }
            "cancelSleepTimer" -> engine(app, result) { it.cancelSleepTimer() }
            "addBookmark" -> {
                val title = call.argument<String>("title")
                if (!ListenHub.isRunning()) return result.error("not_playing", "no book is loaded", null)
                ListenHub.withEngineIfRunning { e ->
                    e.addBookmark(title) { map ->
                        if (map == null) result.error("not_playing", "no book is loaded", null) else result.success(map)
                    }
                }
            }
            "setSettings" -> {
                val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                // Keys Dart leaves out keep their stored value (the download settings come separately).
                val j = store.settings.toJson()
                for ((k, v) in args) if (k is String && v != null) j.put(k, v)
                val s = ListenSettings.fromJson(j)
                store.settings = s
                // Applies to a running engine; with none, the service reads the stored settings when it starts.
                result.success(true)
                ListenHub.withEngineIfRunning { it.setSettings(s) }
                // The widget style may have changed.
                io.github.aaronified.tippani.listen.widget.WidgetUpdater.refresh(app)
                // Wi-Fi only may have changed under a waiting download.
                if (DownloadGraph.manager(app).hasWork()) DownloadJobs.schedule(app)
            }
            "snapshot" -> result.success(ListenHub.snapshot())
            else -> if (!DownloadChannel.handle(app, call, result) && !ClipChannel.handle(app, call, result)) result.notImplemented()
        }
    }

    /// For commands that mean nothing without a running service: with none, they are a no-op.
    private fun engine(app: Context, result: MethodChannel.Result, block: (ListenEngine) -> Unit) {
        ListenHub.withEngineIfRunning(block)
        result.success(true)
    }
}
