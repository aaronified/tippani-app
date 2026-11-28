package io.github.aaronified.tippani.listen

import android.content.Context
import android.net.ConnectivityManager
import java.io.File

/// The process-wide download pieces, kept apart from [ListenGraph] so the two do not share a file: one
/// [DownloadManager] (so one queue), and the local-session store.
object DownloadGraph {
    @Volatile
    private var managerInstance: DownloadManager? = null

    @Volatile
    private var sessionsInstance: LocalSessions? = null

    fun manager(context: Context): DownloadManager =
        managerInstance ?: synchronized(this) {
            managerInstance ?: build(context.applicationContext).also { managerInstance = it }
        }

    /// Tells the Android Auto browse tree which books are on the phone, so its Downloads tab lists them. The
    /// service calls this when it starts, so a cold car connection sees the books with no app running.
    fun installBrowseSource(context: Context) {
        val app = context.applicationContext
        DownloadedBooks.source = object : DownloadedBooksSource {
            override fun books(): List<BrowseBook> {
                val m = manager(app)
                return m.records().filter { it.state == DlState.DONE }.map { r ->
                    BrowseBook(
                        id = r.itemId,
                        title = r.title,
                        author = r.author,
                        coverUrl = m.coverFile(r.itemId)?.let { android.net.Uri.fromFile(it).toString() },
                        durationSeconds = r.duration.takeIf { it > 0 },
                    )
                }
            }
        }
    }

    fun sessions(context: Context): LocalSessions =
        sessionsInstance ?: synchronized(this) {
            sessionsInstance ?: LocalSessions(ListenGraph.store(context).kv).also { sessionsInstance = it }
        }

    private fun build(app: Context): DownloadManager {
        val store = ListenGraph.store(app)
        val net = ListenGraph.net(app)
        val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return DownloadManager(
            store = DownloadStore(store.kv),
            files = AppDownloadFiles(File(app.filesDir, "listen/abs")),
            transport = OkHttpTransport(net.streamClient()) { net.serverUrl() },
            planner = { id -> DownloadPlan.parse(id, net.expandedItem(id)) },
            settings = { store.settings },
            network = NetworkInfo {
                try {
                    cm.isActiveNetworkMetered
                } catch (e: Exception) {
                    false
                }
            },
            onChange = { DownloadHub.changed(app) },
            onWork = { DownloadJobs.schedule(app) },
        )
    }

    /// Sends the finished local sessions to ABS. An event does this: the service starting, the network
    /// returning, the next play, the app opening. With no sign-in or no network they simply stay.
    suspend fun uploadSessions(context: Context): Int {
        val app = context.applicationContext
        val net = ListenGraph.net(app)
        val device = ListenGraph.store(app).deviceId()
        return sessions(app).uploadAll { net.uploadLocalSession(it.toAbsJson(device)) }
    }
}

/// Throttle for the download list: at most one send a second, and the last change is never lost.
class SendThrottle(private val now: () -> Long, private val postLater: (Long, () -> Unit) -> Unit, private val intervalMs: Long = 1000) {
    private var last = Long.MIN_VALUE / 2
    private var pending = false

    /// Calls [send] now when a second has passed, else once at the end of the second.
    @Synchronized
    fun request(send: () -> Unit) {
        val wait = last + intervalMs - now()
        if (wait <= 0) {
            last = now()
            send()
        } else if (!pending) {
            pending = true
            postLater(wait) {
                synchronized(this) {
                    pending = false
                    last = now()
                }
                send()
            }
        }
    }
}
