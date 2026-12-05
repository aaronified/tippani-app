package io.github.aaronified.tippani.listen

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/// Sends the download list to Dart (EventChannel `listen_downloads`) and to the job's notification, at most
/// once a second.
object DownloadHub {
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private val listeners = java.util.concurrent.CopyOnWriteArrayList<(List<Map<String, Any?>>) -> Unit>()
    private val throttle = SendThrottle({ SystemClock.elapsedRealtime() }, { ms, run -> main.postDelayed(run, ms) })

    fun setSink(s: EventChannel.EventSink?) {
        sink = s
    }

    fun addListener(l: (List<Map<String, Any?>>) -> Unit) {
        listeners.add(l)
    }

    fun removeListener(l: (List<Map<String, Any?>>) -> Unit) {
        listeners.remove(l)
    }

    /// Any thread.
    fun changed(app: Context) {
        throttle.request {
            main.post {
                val list = DownloadGraph.manager(app).snapshot()
                sink?.success(list)
                listeners.forEach { it(list) }
            }
        }
    }
}

/// The download half of the Flutter channel. The calls are on the same MethodChannel as the player
/// ([ListenChannel]); the progress list is a second EventChannel. The contract is in lib/listen/README.md.
object DownloadChannel {
    const val EVENTS = "io.github.aaronified.tippani/listen_downloads"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    fun register(messenger: BinaryMessenger, app: Context) {
        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                DownloadHub.setSink(events)
                events?.success(DownloadGraph.manager(app).snapshot())
            }

            override fun onCancel(arguments: Any?) {
                DownloadHub.setSink(null)
            }
        })
    }

    /// Returns false when [call] is not a download call.
    fun handle(app: Context, call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "download" -> {
                val id = call.argument<String>("itemId")
                if (id.isNullOrBlank()) result.error("bad_args", "itemId is required", null) else {
                    DownloadGraph.manager(app).enqueue(id, call.argument<String>("title") ?: "", call.argument<String>("author") ?: "")
                    result.success(true)
                }
            }
            "cancelDownload" -> {
                val id = call.argument<String>("itemId")
                if (id.isNullOrBlank()) result.error("bad_args", "itemId is required", null) else {
                    DownloadGraph.manager(app).cancel(id)
                    result.success(true)
                }
            }
            "deleteDownload" -> {
                val id = call.argument<String>("itemId")
                if (id.isNullOrBlank()) result.error("bad_args", "itemId is required", null) else {
                    // A book that is playing from these files stops first, and is not offered as the last book.
                    ListenHub.withEngineIfRunning { it.unload(id) }
                    val store = ListenGraph.store(app)
                    store.lastBook?.let { if (it.itemId == id && it.playMethod == "local") store.lastBook = null }
                    DownloadGraph.manager(app).delete(id)
                    result.success(true)
                }
            }
            "downloads" -> result.success(DownloadGraph.manager(app).snapshot())
            "posters" -> result.success(Posters.all(app))
            "backfillDownloads" -> {
                scope.launch { DownloadGraph.manager(app).backfill() }
                result.success(true)
            }
            "uploadLocalSessions" -> scope.launch {
                result.success(try {
                    DownloadGraph.uploadSessions(app)
                } catch (e: Exception) {
                    0
                })
            }
            else -> return false
        }
        return true
    }
}
