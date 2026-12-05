package io.github.aaronified.tippani.listen

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.Closeable
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.atomic.AtomicBoolean

/// One answer to a file request. [totalLength] is the whole file's length when the answer says it (the
/// `Content-Range` total of a 206, or the `Content-Length` of a 200), else -1.
class DlResponse(val status: Int, val totalLength: Long, val body: InputStream?, private val closer: Closeable?) : Closeable {
    override fun close() {
        closer?.close()
    }
}

/// The blocking HTTP side of a download, so the transfer loop can be tested without a phone. [get] asks for
/// [path] from byte [from] on (a `Range` header when [from] is above 0). It throws [IOException] when there
/// is no answer and [AbsError] when there is no sign-in.
interface DownloadTransport {
    fun get(path: String, from: Long): DlResponse
}

/// The disk side of a download.
interface DownloadFiles {
    fun itemDir(itemId: String): File
    fun usableSpace(): Long
    fun open(file: File, append: Boolean): OutputStream
}

class AppDownloadFiles(private val root: File) : DownloadFiles {
    override fun itemDir(itemId: String): File = File(root, itemId.filter { it.isLetterOrDigit() || it == '-' || it == '_' })

    override fun usableSpace(): Long {
        root.mkdirs()
        return root.usableSpace
    }

    override fun open(file: File, append: Boolean): OutputStream = FileOutputStream(file, append)
}

/// Whether the phone is on a metered network.
fun interface NetworkInfo {
    fun isMetered(): Boolean
}

/// The transport the app uses: ExoPlayer's own client ([AbsNet.streamClient]) puts the Bearer header on every
/// request to the server and refreshes once on a 401, so tokens are never handled here.
class OkHttpTransport(private val client: OkHttpClient, private val serverUrl: () -> String?) : DownloadTransport {
    override fun get(path: String, from: Long): DlResponse {
        val base = serverUrl() ?: throw AbsError(AbsFailure.UNAUTHORISED)
        val b = Request.Builder().url(base + path)
        if (from > 0) b.header("Range", "bytes=$from-")
        val r = client.newCall(b.build()).execute()
        val total = when (r.code) {
            206 -> r.header("Content-Range")?.substringAfterLast('/')?.toLongOrNull() ?: -1L
            200 -> r.body?.contentLength() ?: -1L
            else -> -1L
        }
        return DlResponse(r.code, total, r.body?.byteStream(), r)
    }
}

/// How fast a download is going: the bytes of the last few seconds over those seconds. Bytes are gathered in
/// quarter-second buckets, so a long download keeps a short list. Pure, so a test drives it with a made-up clock.
class RateMeter(private val windowMs: Long = 4000, private val bucketMs: Long = 250) {
    private val starts = ArrayDeque<Long>()
    private val sizes = ArrayDeque<Long>()
    private var since = 0L

    @Synchronized
    fun reset() {
        starts.clear()
        sizes.clear()
        since = 0L
    }

    @Synchronized
    fun add(bytes: Int, nowMs: Long) {
        if (since == 0L) since = nowMs
        val bucket = nowMs - nowMs % bucketMs
        if (starts.isNotEmpty() && starts.last() == bucket) sizes[sizes.size - 1] = sizes.last() + bytes
        else {
            starts.addLast(bucket)
            sizes.addLast(bytes.toLong())
        }
        trim(nowMs)
    }

    /// Bytes a second over the last [windowMs] (or over the time since the start, when that is shorter, but at
    /// least a second so the first chunk does not read as a burst). Zero when nothing arrived in the window.
    @Synchronized
    fun perSecond(nowMs: Long): Long {
        trim(nowMs)
        if (sizes.isEmpty()) return 0L
        val span = (nowMs - maxOf(since, nowMs - windowMs)).coerceAtLeast(1000L)
        return sizes.sum() * 1000L / span
    }

    private fun trim(nowMs: Long) {
        while (starts.isNotEmpty() && starts.first() + bucketMs <= nowMs - windowMs) {
            starts.removeFirst()
            sizes.removeFirst()
        }
    }
}

/// A failure with its reason. Never carries a token or an address.
class DlFailure(val error: DlError, val detail: String? = null) : Exception(error.code)

private class StoppedByUser : Exception()

/// Downloads a book's audio files in order into `<root>/<itemId>/<index>.<ext>`, one book at a time.
///
/// A file is written as `<name>.part` and renamed only when its length equals the size the server reported,
/// so a file with its final name is complete and nothing else is. A `.part` is resumed from its length with
/// `Range`. Nothing is ever evicted. The loop is plain: it knows nothing of Android, so a test drives it with
/// a fake transport and disk. [ListenDownloads] wires it to the job scheduler and the channel.
class DownloadManager(
    private val store: DownloadStore,
    private val files: DownloadFiles,
    private val transport: DownloadTransport,
    private val planner: suspend (String) -> DownloadPlan,
    private val settings: () -> ListenSettings,
    private val network: NetworkInfo,
    /// Called on every change of state or progress; the caller throttles.
    private val onChange: () -> Unit = {},
    /// Called when a queued download needs a runner.
    private val onWork: () -> Unit = {},
    /// The clock, in milliseconds, that the speed is read against.
    private val nowMs: () -> Long = { System.currentTimeMillis() },
) {
    /// How fast the download going now is moving, for the Downloads screen.
    private val rate = RateMeter()

    private val running = AtomicBoolean(false)

    @Volatile
    private var current: String? = null

    @Volatile
    private var stopFor: String? = null

    init {
        // A process that died mid-download left "downloading" behind; the files say how far it got.
        for (r in store.all()) {
            when (r.state) {
                DlState.DOWNLOADING -> store.put(recount(r.copy(state = DlState.QUEUED)))
                DlState.DONE -> if (!complete(r)) store.put(recount(r.copy(state = DlState.FAILED, error = DlError.OTHER)))
                else -> store.put(recount(r), persist = false)
            }
        }
    }

    // ---- what Dart and the player ask

    fun enqueue(itemId: String, title: String = "", author: String = "") {
        val old = store.get(itemId)
        if (old != null && old.state == DlState.DONE && complete(old)) return
        val base = old ?: DlRecord(itemId, title, author, DlState.QUEUED)
        store.put(recount(base.copy(state = DlState.QUEUED, error = null, detail = null)))
        onChange()
        onWork()
    }

    /// Stops a download and removes what it wrote. For one that is running this takes effect at the next chunk.
    fun cancel(itemId: String) = remove(itemId)

    fun delete(itemId: String) = remove(itemId)

    private fun remove(itemId: String) {
        if (current == itemId) {
            stopFor = itemId
            return
        }
        wipe(itemId)
    }

    private fun wipe(itemId: String) {
        files.itemDir(itemId).deleteRecursively()
        store.remove(itemId)
        onChange()
    }

    fun isDownloaded(itemId: String): Boolean = store.get(itemId)?.let { it.state == DlState.DONE && complete(it) } ?: false

    /// The record of a book that can be played from disk: every file is there at its reported length.
    fun localBook(itemId: String): DlRecord? = store.get(itemId)?.takeIf { it.state == DlState.DONE && complete(it) }

    fun file(itemId: String, t: DlTrack): File = File(files.itemDir(itemId), t.fileName)

    fun coverFile(itemId: String): File? = File(files.itemDir(itemId), COVER).takeIf { it.isFile && it.length() > 0 }

    /// Fills in the poster and descriptive fields of finished downloads that lack them, such as books saved
    /// before these were kept. Needs the server; each failure leaves that book as it was.
    suspend fun backfill() {
        for (r in store.all()) {
            if (r.state != DlState.DONE || (r.details != null && coverFile(r.itemId) != null)) continue
            try {
                if (r.details == null) {
                    val plan = planner(r.itemId)
                    store.get(r.itemId)?.let { store.put(it.copy(details = plan.details)) }
                    onChange()
                }
                fetchCover(r)
                onChange()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // Offline or signed out: try again the next time the screen opens.
            }
        }
    }

    /// Every download record, for the browse tree's Downloads tab.
    fun records(): List<DlRecord> = store.all()

    fun hasWork(): Boolean = store.all().any { it.state == DlState.QUEUED || it.state == DlState.PAUSED }

    fun snapshot(): List<Map<String, Any?>> = store.all().map { r ->
        mapOf(
            "itemId" to r.itemId,
            "title" to r.title,
            "author" to r.author,
            "state" to r.state.code,
            "bytesDone" to if (r.state == DlState.DONE) r.bytesTotal else r.bytesDone,
            "bytesTotal" to r.bytesTotal,
            "bytesPerSecond" to if (r.state == DlState.DOWNLOADING) rate.perSecond(nowMs()) else 0L,
            "tracks" to r.tracks.size,
            "error" to r.error?.code,
            "errorDetail" to r.detail,
            "narrator" to r.details?.narrator.orEmpty(),
            "series" to r.details?.series.orEmpty(),
            "description" to r.details?.description.orEmpty(),
            "year" to r.details?.year.orEmpty(),
        )
    }

    // ---- the transfer loop

    /// Runs the queue until it is empty or cannot go on. A second call while one is running returns at once.
    suspend fun runQueue() {
        if (!running.compareAndSet(false, true)) return
        try {
            for (r in store.all()) if (r.state == DlState.PAUSED) store.put(r.copy(state = DlState.QUEUED, error = null, detail = null))
            while (true) {
                val next = store.all().firstOrNull { it.state == DlState.QUEUED } ?: break
                if (!process(next.itemId)) break
            }
        } finally {
            current = null
            running.set(false)
        }
    }

    /// Returns false when the whole queue has to stop.
    private suspend fun process(itemId: String): Boolean {
        if (settings().wifiOnly && network.isMetered()) {
            holdAll(DlState.PAUSED, DlError.WIFI)
            return false
        }
        current = itemId
        stopFor = null
        var rec = store.get(itemId) ?: return true
        store.put(rec.copy(state = DlState.DOWNLOADING, error = null, detail = null).also { rec = it })
        onChange()
        try {
            if (rec.tracks.isEmpty()) {
                val plan = try {
                    planner(itemId)
                } catch (e: AbsError) {
                    throw DlFailure(if (e.failure == AbsFailure.UNAUTHORISED) DlError.UNAUTHORISED else DlError.NETWORK)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    throw DlFailure(DlError.OTHER)
                }
                if (plan.tracks.isEmpty()) throw DlFailure(DlError.OTHER)
                rec = recount(
                    rec.copy(
                        title = plan.title.ifEmpty { rec.title }, author = plan.author.ifEmpty { rec.author },
                        duration = plan.duration, chapters = plan.chapters, tracks = plan.tracks,
                        details = plan.details,
                    ),
                )
                store.put(rec)
                onChange()
            }
            checkCeiling(rec)
            fetchCover(rec)
            for (t in rec.tracks) {
                rec = fetch(rec, t)
            }
            val last = store.get(itemId) ?: return true
            store.put(last.copy(state = DlState.DONE, error = null, detail = null, bytesDone = last.bytesTotal))
            return true
        } catch (e: StoppedByUser) {
            wipe(itemId)
            return true
        } catch (e: CancellationException) {
            // The system stopped the job. What is on disk stays; the next run carries on from it.
            store.get(itemId)?.let { store.put(it.copy(state = DlState.QUEUED)) }
            throw e
        } catch (e: DlFailure) {
            val cur = store.get(itemId) ?: rec
            val paused = e.error == DlError.WIFI
            val state = if (paused) DlState.PAUSED else DlState.FAILED
            store.put(cur.copy(state = state, error = e.error, detail = e.detail))
            // With no sign-in, no network or no Wi-Fi the rest of the queue would stop the same way.
            if (paused || e.error == DlError.NETWORK || e.error == DlError.UNAUTHORISED) {
                holdAll(state, e.error)
                return false
            }
            return true
        } finally {
            current = null
            onChange()
        }
    }

    private fun holdAll(state: DlState, error: DlError) {
        for (r in store.all()) if (r.state == DlState.QUEUED || r.state == DlState.DOWNLOADING) {
            store.put(r.copy(state = state, error = error, detail = null))
        }
        onChange()
    }

    private fun checkCeiling(rec: DlRecord) {
        val ceiling = settings().storageCeilingBytes
        if (ceiling <= 0) return
        val others = store.all().filter { it.itemId != rec.itemId }.sumOf { if (it.state == DlState.DONE) it.bytesTotal else it.bytesDone }
        if (others + rec.bytesTotal > ceiling) throw DlFailure(DlError.STORAGE, "ceiling")
    }

    private fun guard(itemId: String) {
        if (stopFor == itemId) throw StoppedByUser()
    }

    /// One file. A file with its final name and the right length is skipped; a `.part` is resumed.
    private suspend fun fetch(rec: DlRecord, t: DlTrack): DlRecord {
        val dir = files.itemDir(rec.itemId)
        dir.mkdirs()
        val done = File(dir, t.fileName)
        val part = File(dir, t.fileName + ".part")
        var size = t.size
        if (done.exists()) {
            if (size > 0 && done.length() == size) return rec
            done.delete()
        }
        var retried = false
        while (true) {
            guard(rec.itemId)
            currentCoroutineContext().ensureActive()
            if (settings().wifiOnly && network.isMetered()) {
                holdAll(DlState.PAUSED, DlError.WIFI)
                throw DlFailure(DlError.WIFI)
            }
            var have = if (part.exists()) part.length() else 0L
            if (size > 0 && have > size) {
                part.delete()
                have = 0
            }
            if (size > 0 && have == size) {
                finish(part, done)
                return rec
            }
            if (size > 0 && size - have > files.usableSpace()) throw DlFailure(DlError.STORAGE, "disk")
            val response = try {
                transport.get(t.path, have)
            } catch (e: AbsError) {
                throw DlFailure(if (e.failure == AbsFailure.UNAUTHORISED) DlError.UNAUTHORISED else DlError.NETWORK)
            } catch (e: IOException) {
                throw DlFailure(DlError.NETWORK)
            }
            response.use { r ->
                when (r.status) {
                    200, 206 -> {}
                    416 -> {
                        // The part is longer than the file or the file changed: start again, once.
                        if (retried) throw DlFailure(DlError.OTHER)
                        retried = true
                        part.delete()
                        return@use
                    }
                    401, 403 -> throw DlFailure(DlError.UNAUTHORISED)
                    else -> throw DlFailure(DlError.OTHER)
                }
                // A server that ignored Range sent the whole file: write it from the start.
                val append = r.status == 206 && have > 0
                if (!append) have = 0
                if (size <= 0 && r.totalLength > 0) {
                    size = r.totalLength
                    val grown = rec.tracks.map { if (it.index == t.index) it.copy(size = size) else it }
                    store.put(store.get(rec.itemId)!!.copy(tracks = grown))
                }
                val body = r.body ?: throw DlFailure(DlError.NETWORK)
                val before = store.get(rec.itemId)!!.let { recountExcept(it, t) }
                transfer(rec.itemId, body, part, append, before, have)
            }
            val len = part.length()
            if (!part.exists()) continue
            if (size > 0 && len == size) {
                finish(part, done)
                return store.get(rec.itemId) ?: rec
            }
            if (size > 0 && len > size) {
                part.delete()
                throw DlFailure(DlError.OTHER)
            }
            // Fewer bytes than promised: the connection ended early. The part stays for the next run.
            if (size <= 0 && len > 0) {
                finish(part, done)
                return store.get(rec.itemId) ?: rec
            }
            throw DlFailure(DlError.NETWORK)
        }
    }

    private suspend fun transfer(itemId: String, input: InputStream, part: File, append: Boolean, bytesBefore: Long, startAt: Long) {
        val out = try {
            files.open(part, append)
        } catch (e: IOException) {
            throw DlFailure(if (isDiskFull(e)) DlError.STORAGE else DlError.OTHER, if (isDiskFull(e)) "disk" else null)
        }
        var written = startAt
        var sinceCheck = 0L
        rate.reset()
        val buf = ByteArray(64 * 1024)
        out.use { o ->
            while (true) {
                guard(itemId)
                currentCoroutineContext().ensureActive()
                val n = try {
                    input.read(buf)
                } catch (e: IOException) {
                    throw DlFailure(DlError.NETWORK)
                }
                if (n < 0) break
                try {
                    o.write(buf, 0, n)
                } catch (e: IOException) {
                    throw DlFailure(if (isDiskFull(e)) DlError.STORAGE else DlError.OTHER, if (isDiskFull(e)) "disk" else null)
                }
                written += n
                sinceCheck += n
                rate.add(n, nowMs())
                store.get(itemId)?.let { store.put(it.copy(bytesDone = bytesBefore + written), persist = false) }
                onChange()
                if (sinceCheck >= 512 * 1024) {
                    sinceCheck = 0
                    if (settings().wifiOnly && network.isMetered()) {
                        holdAll(DlState.PAUSED, DlError.WIFI)
                        throw DlFailure(DlError.WIFI)
                    }
                }
            }
        }
    }

    private fun finish(part: File, done: File) {
        if (done.exists()) done.delete()
        if (!part.renameTo(done)) throw DlFailure(DlError.OTHER)
    }

    private fun isDiskFull(e: IOException): Boolean {
        val m = (e.message ?: "").lowercase()
        return m.contains("enospc") || m.contains("no space left") || m.contains("disk full")
    }

    /// The cover needs no token and no size check; a missing one never fails the download.
    private suspend fun fetchCover(rec: DlRecord) {
        val dir = files.itemDir(rec.itemId)
        val final = File(dir, COVER)
        if (final.isFile && final.length() > 0) return
        // The cover comes before the audio, so the folder may not exist yet.
        dir.mkdirs()
        val part = File(dir, "$COVER.part")
        try {
            transport.get("/api/items/${rec.itemId}/cover", 0).use { r ->
                if (r.status != 200) return
                val body = r.body ?: return
                files.open(part, false).use { o -> body.copyTo(o) }
            }
            if (part.length() > 0) finish(part, final)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            part.delete()
        }
    }

    // ---- what is on disk

    private fun complete(r: DlRecord): Boolean {
        if (r.tracks.isEmpty()) return false
        val dir = files.itemDir(r.itemId)
        return r.tracks.all { t -> t.size > 0 && File(dir, t.fileName).let { it.isFile && it.length() == t.size } }
    }

    /// Bytes on disk for a record: whole files at their length, a part at its length.
    private fun recount(r: DlRecord): DlRecord {
        val dir = files.itemDir(r.itemId)
        val n = r.tracks.sumOf { t ->
            val f = File(dir, t.fileName)
            val p = File(dir, t.fileName + ".part")
            if (f.isFile) f.length() else if (p.isFile) p.length() else 0L
        }
        return r.copy(bytesDone = n)
    }

    /// Bytes on disk for every file of [r] but [skip].
    private fun recountExcept(r: DlRecord, skip: DlTrack): Long = recount(r.copy(tracks = r.tracks.filter { it.index != skip.index })).bytesDone

    companion object {
        const val COVER = "cover.jpg"
    }
}
