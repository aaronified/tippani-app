package io.github.aaronified.tippani.listen

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import okio.Buffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.nio.file.Files
import java.util.Collections
import java.util.concurrent.atomic.AtomicInteger

/// The transfer loop against a MockWebServer that honours `Range`, with a temp directory for a disk.
class DownloadManagerTest {
    private lateinit var server: MockWebServer
    private lateinit var root: File
    private val requests = Collections.synchronizedList(ArrayList<RecordedRequest>())
    private val bodies = HashMap<String, ByteArray>()
    private val inflight = AtomicInteger()
    private val maxInflight = AtomicInteger()
    private var truncateTo = -1

    private var settings = ListenSettings(wifiOnly = false)
    private var metered = false

    @Before
    fun start() {
        root = Files.createTempDirectory("dl-test").toFile()
        server = MockWebServer()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val now = inflight.incrementAndGet()
                maxInflight.updateAndGet { maxOf(it, now) }
                try {
                    requests.add(request)
                    val path = request.path ?: ""
                    if (path.endsWith("/cover")) return MockResponse().setBody("jpeg")
                    val data = bodies[path] ?: return MockResponse().setResponseCode(404)
                    Thread.sleep(20)
                    val range = request.getHeader("Range")
                    val from = range?.removePrefix("bytes=")?.removeSuffix("-")?.toLongOrNull()
                    if (from != null) {
                        if (from >= data.size) return MockResponse().setResponseCode(416)
                        val slice = data.copyOfRange(from.toInt(), data.size)
                        return MockResponse().setResponseCode(206)
                            .setHeader("Content-Range", "bytes $from-${data.size - 1}/${data.size}")
                            .setBody(Buffer().write(slice))
                    }
                    val body = if (truncateTo >= 0) data.copyOfRange(0, truncateTo) else data
                    // A truncated answer still claims the whole length, as a dropped connection would.
                    return MockResponse().setBody(Buffer().write(body)).apply {
                        if (truncateTo >= 0) {
                            setHeader("Content-Length", data.size.toString())
                            socketPolicy = okhttp3.mockwebserver.SocketPolicy.DISCONNECT_AT_END
                        }
                    }
                } finally {
                    inflight.decrementAndGet()
                }
            }
        }
        server.start()
    }

    @After
    fun stop() {
        server.shutdown()
        root.deleteRecursively()
    }

    private fun bytes(n: Int, seed: Int = 1) = ByteArray(n) { ((it * 31 + seed) % 251).toByte() }

    private fun path(item: String, ino: String) = "/api/items/$item/file/$ino"

    private fun plan(item: String, vararg sizes: Int): DownloadPlan {
        var offset = 0.0
        val tracks = sizes.mapIndexed { i, s ->
            bodies[path(item, "ino$i")] = bytes(s, i + item.length)
            DlTrack(i, "mp3", path(item, "ino$i"), s.toLong(), offset, 100.0, "audio/mpeg").also { offset += 100.0 }
        }
        return DownloadPlan("Book $item", "Author", offset, listOf(Chapter("One", 0.0, offset)), tracks)
    }

    private fun manager(
        plans: Map<String, DownloadPlan>,
        files: DownloadFiles = AppDownloadFiles(root),
        kv: KeyValue = MapKeyValue(),
    ): DownloadManager = DownloadManager(
        store = DownloadStore(kv),
        files = files,
        transport = OkHttpTransport(OkHttpClient()) { server.url("/").toString().trimEnd('/') },
        planner = { id -> plans[id] ?: throw AbsError(AbsFailure.SERVER) },
        settings = { settings },
        network = NetworkInfo { metered },
    )

    private fun fileRequests() = requests.filter { it.path?.contains("/file/") == true }

    @Test
    fun resumesFromThePartLengthWithRange() = runBlocking {
        val p = plan("a", 5000)
        val m = manager(mapOf("a" to p))
        val dir = File(root, "a").apply { mkdirs() }
        File(dir, "0.mp3.part").writeBytes(bodies[path("a", "ino0")]!!.copyOfRange(0, 1200))
        m.enqueue("a")
        m.runQueue()
        assertEquals("bytes=1200-", fileRequests().single().getHeader("Range"))
        assertTrue(File(dir, "0.mp3").readBytes().contentEquals(bodies[path("a", "ino0")]))
        assertFalse(File(dir, "0.mp3.part").exists())
        assertTrue(m.isDownloaded("a"))
        assertNotNull(m.coverFile("a"))
    }

    @Test
    fun keepsTheDetailsWithTheDownload() = runBlocking {
        val d = Details("Narrator N", "Saga", "About it", "1999")
        val m = manager(mapOf("a" to plan("a", 100).copy(details = d)))
        m.enqueue("a")
        m.runQueue()
        val s = m.snapshot().single()
        assertEquals("Narrator N", s["narrator"])
        assertEquals("Saga", s["series"])
        assertEquals("About it", s["description"])
        assertEquals("1999", s["year"])
    }

    @Test
    fun backfillGivesAnOlderDownloadItsPosterAndDetails() = runBlocking {
        val kv = MapKeyValue()
        val d = Details("Narrator N")
        val p = plan("a", 100).copy(details = d)
        val m = manager(mapOf("a" to p), kv = kv)
        m.enqueue("a")
        m.runQueue()
        // As a build before these were kept left it: finished, no details, no poster.
        val store = DownloadStore(kv)
        store.put(store.get("a")!!.copy(details = null))
        File(root, "a/${DownloadManager.COVER}").delete()
        assertNull(m.coverFile("a"))
        m.backfill()
        assertNotNull(m.coverFile("a"))
        assertEquals("Narrator N", m.snapshot().single()["narrator"])
    }

    @Test
    fun aFileCountsOnlyAtTheReportedLength() = runBlocking {
        val p = plan("a", 5000)
        val m = manager(mapOf("a" to p))
        val dir = File(root, "a")
        // A final-named file of the wrong length is not trusted: it is fetched again.
        dir.mkdirs()
        File(dir, "0.mp3").writeBytes(ByteArray(10))
        m.enqueue("a")
        m.runQueue()
        assertEquals(5000L, File(dir, "0.mp3").length())
        assertTrue(m.isDownloaded("a"))
        // And a download that ends early is never marked complete.
        m.delete("a")
        truncateTo = 3000
        m.enqueue("a")
        m.runQueue()
        assertFalse(File(dir, "0.mp3").exists())
        assertEquals(3000L, File(dir, "0.mp3.part").length())
        assertFalse(m.isDownloaded("a"))
        assertNull(m.localBook("a"))
        val state = m.snapshot().single()
        assertEquals("failed", state["state"])
        assertEquals("network", state["error"])
    }

    @Test
    fun aFullDiskStopsCleanly() = runBlocking {
        val p = plan("a", 400_000)
        val failing = object : DownloadFiles by AppDownloadFiles(root) {
            override fun open(file: File, append: Boolean): OutputStream {
                val real = java.io.FileOutputStream(file, append)
                return object : OutputStream() {
                    var n = 0
                    override fun write(b: Int) = real.write(b)
                    override fun write(b: ByteArray, off: Int, len: Int) {
                        if (n + len > 100_000) throw IOException("write failed: ENOSPC (No space left on device)")
                        n += len
                        real.write(b, off, len)
                    }

                    override fun close() = real.close()
                }
            }
        }
        val m = manager(mapOf("a" to p), files = failing)
        m.enqueue("a")
        m.runQueue()
        val s = m.snapshot().single()
        assertEquals("failed", s["state"])
        assertEquals("storage", s["error"])
        assertEquals("disk", s["errorDetail"])
        assertFalse(File(root, "a/0.mp3").exists())
        assertFalse(m.isDownloaded("a"))
    }

    @Test
    fun notEnoughFreeSpaceRefusesBeforeAnyRequest() = runBlocking {
        val p = plan("a", 5000)
        val tiny = object : DownloadFiles by AppDownloadFiles(root) {
            override fun usableSpace(): Long = 1000
        }
        val m = manager(mapOf("a" to p), files = tiny)
        m.enqueue("a")
        m.runQueue()
        assertEquals("storage", m.snapshot().single()["error"])
        assertEquals(0, fileRequests().size)
    }

    @Test
    fun theCeilingRefusesADownloadThatWouldExceedIt() = runBlocking {
        settings = ListenSettings(wifiOnly = false, storageCeilingBytes = 6000)
        val m = manager(mapOf("a" to plan("a", 4000), "b" to plan("b", 4000)))
        m.enqueue("a")
        m.runQueue()
        assertTrue(m.isDownloaded("a"))
        val before = fileRequests().size
        m.enqueue("b")
        m.runQueue()
        val b = m.snapshot().first { it["itemId"] == "b" }
        assertEquals("failed", b["state"])
        assertEquals("storage", b["error"])
        assertEquals("ceiling", b["errorDetail"])
        assertEquals(before, fileRequests().size)
        assertTrue(m.isDownloaded("a"))
    }

    @Test
    fun theQueueRunsOneBookAtATimeInOrder() = runBlocking {
        val m = manager(mapOf("a" to plan("a", 3000, 3000), "b" to plan("b", 3000), "c" to plan("c", 3000)))
        m.enqueue("a")
        m.enqueue("b")
        m.enqueue("c")
        // Two runners at once: the second returns at once and nothing is fetched twice.
        listOf(async(Dispatchers.IO) { m.runQueue() }, async(Dispatchers.IO) { m.runQueue() }).awaitAll()
        assertEquals(1, maxInflight.get())
        val order = fileRequests().map { it.path!!.substringAfter("/items/").substringBefore("/") }
        assertEquals(listOf("a", "a", "b", "c"), order)
        assertTrue(listOf("a", "b", "c").all { m.isDownloaded(it) })
    }

    @Test
    fun wifiOnlyWaitsOnAMeteredNetworkAndRunsOnceItIsNot() = runBlocking {
        settings = ListenSettings(wifiOnly = true)
        metered = true
        val m = manager(mapOf("a" to plan("a", 3000)))
        m.enqueue("a")
        m.runQueue()
        val s = m.snapshot().single()
        assertEquals("paused", s["state"])
        assertEquals("wifi", s["error"])
        assertEquals(0, fileRequests().size)
        assertTrue(m.hasWork())
        metered = false
        m.runQueue()
        assertEquals("done", m.snapshot().single()["state"])
    }

    @Test
    fun deletingRemovesTheFilesAndTheRecord() = runBlocking {
        val m = manager(mapOf("a" to plan("a", 2000)))
        m.enqueue("a")
        m.runQueue()
        assertTrue(File(root, "a/0.mp3").exists())
        m.delete("a")
        assertFalse(File(root, "a").exists())
        assertTrue(m.snapshot().isEmpty())
    }

    @Test
    fun aDownloadIsRememberedAcrossARestart() = runBlocking {
        val kv = MapKeyValue()
        val plans = mapOf("a" to plan("a", 2000))
        manager(plans, kv = kv).also {
            it.enqueue("a")
            it.runQueue()
        }
        val again = manager(plans, kv = kv)
        assertTrue(again.isDownloaded("a"))
        val book = again.localBook("a")!!
        assertEquals("Book a", book.title)
        assertEquals(1, book.chapters.size)
        // The file going missing means it is no longer a local book.
        File(root, "a/0.mp3").delete()
        assertNull(manager(plans, kv = kv).localBook("a"))
    }

    @Test
    fun theExpandedItemIsReadIntoAPlan() {
        val item = org.json.JSONObject(
            """
            {"id":"li-1","media":{"duration":300.5,"metadata":{"title":"Sapiens","authorName":"Yuval"},
             "chapters":[{"id":0,"title":"One","start":0,"end":100},{"id":1,"title":"Two","start":100,"end":300.5}],
             "audioFiles":[{"ino":"22","index":2,"metadata":{"ext":".m4b","size":2000},"duration":100.5,"mimeType":"audio/mp4"},
                           {"ino":"11","index":1,"metadata":{"ext":".m4b","size":3000},"duration":200,"mimeType":"audio/mp4"}],
             "tracks":[{"index":2,"startOffset":200,"duration":100.5,"mimeType":"audio/mp4","contentUrl":"/api/items/li-1/file/22"},
                       {"index":1,"startOffset":0,"duration":200,"mimeType":"audio/mp4","contentUrl":"/api/items/li-1/file/11"}]}}
            """.trimIndent(),
        )
        val p = DownloadPlan.parse("li-1", item)
        assertEquals("Sapiens", p.title)
        assertEquals("Yuval", p.author)
        assertEquals(300.5, p.duration, 0.001)
        assertEquals(2, p.chapters.size)
        assertEquals(listOf("/api/items/li-1/file/11", "/api/items/li-1/file/22"), p.tracks.map { it.path })
        assertEquals(listOf(3000L, 2000L), p.tracks.map { it.size })
        assertEquals(listOf("0.m4b", "1.m4b"), p.tracks.map { it.fileName })
        assertEquals(200.0, p.tracks[1].offset, 0.001)
    }

    @Test
    fun theSnapshotCarriesTheChannelFields() = runBlocking {
        val m = manager(mapOf("a" to plan("a", 2000, 1000)))
        m.enqueue("a", "Hint", "Someone")
        assertEquals("queued", m.snapshot().single()["state"])
        m.runQueue()
        val s = m.snapshot().single()
        assertEquals(setOf("itemId", "title", "author", "state", "bytesDone", "bytesTotal", "bytesPerSecond", "tracks", "error", "errorDetail", "narrator", "series", "description", "year"), s.keys)
        assertEquals(3000L, s["bytesDone"])
        assertEquals(3000L, s["bytesTotal"])
        assertEquals(2, s["tracks"])
        assertNull(s["error"])
        assertTrue(m.coverFile(s["itemId"] as String)!!.name.endsWith("cover.jpg"))
    }
}
