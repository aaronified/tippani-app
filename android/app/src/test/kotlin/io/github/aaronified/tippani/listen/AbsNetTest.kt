package io.github.aaronified.tippani.listen

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.util.concurrent.atomic.AtomicInteger

private class MemoryStore(var json: String?) : ConnectionStore {
    val writes = AtomicInteger()
    override fun read(): String? = json
    override fun write(json: String) {
        this.json = json
        writes.incrementAndGet()
    }
}

class AbsNetTest {
    private lateinit var server: MockWebServer
    private val refreshes = AtomicInteger()
    private val seenAuth = java.util.Collections.synchronizedList(ArrayList<String>())

    private fun connection(access: String, refresh: String) = JSONObject()
        .put("serverUrl", server.url("/").toString().trimEnd('/'))
        .put("tokens", JSONObject().put("access", access).put("refresh", refresh).put("userId", "u").put("username", "n").put("isRoot", false))
        .toString()

    @Before
    fun start() {
        server = MockWebServer()
        server.start()
    }

    @After
    fun stop() {
        server.shutdown()
    }

    private fun serve(refreshStatus: Int = 200, refreshDelayMs: Long = 150) {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.path ?: ""
                if (path == "/auth/refresh") {
                    refreshes.incrementAndGet()
                    Thread.sleep(refreshDelayMs)
                    return if (refreshStatus == 200) {
                        MockResponse().setBody("""{"user":{"accessToken":"new-access","refreshToken":"new-refresh"}}""")
                    } else {
                        MockResponse().setResponseCode(refreshStatus)
                    }
                }
                val auth = request.getHeader("Authorization") ?: ""
                seenAuth.add(auth)
                return if (auth == "Bearer new-access") MockResponse().setBody("OK") else MockResponse().setResponseCode(401)
            }
        }
    }

    @Test
    fun twoConcurrent401sCauseExactlyOneRefresh() {
        serve()
        val store = MemoryStore(connection("old-access", "old-refresh"))
        val net = AbsNet(store)
        runBlocking {
            listOf(
                async(Dispatchers.Default) { net.sync("s1", 10.0, 1.0, 100.0) },
                async(Dispatchers.Default) { net.createBookmark("item", 5, "t") },
            ).awaitAll()
        }
        assertEquals(1, refreshes.get())
        // Each call went out with the old token, then once more with the new one.
        assertEquals(2, seenAuth.count { it == "Bearer old-access" })
        assertEquals(2, seenAuth.count { it == "Bearer new-access" })
        val tokens = JSONObject(store.json!!).getJSONObject("tokens")
        assertEquals("new-access", tokens.getString("access"))
        assertEquals("new-refresh", tokens.getString("refresh"))
        // The rest of the entry is kept as Dart wrote it.
        assertEquals("u", tokens.getString("userId"))
    }

    @Test
    fun theRotatedPairIsWrittenBeforeRefreshReturns() {
        serve(refreshDelayMs = 0)
        val store = MemoryStore(connection("old-access", "old-refresh"))
        val net = AbsNet(store)
        val t = runBlocking { net.refreshAfter("old-access") }
        assertEquals("new-access", t.access)
        assertEquals(1, store.writes.get())
        assertTrue(store.json!!.contains("new-refresh"))
    }

    @Test
    fun aStaleTokenThatAlreadyChangedNeedsNoRequest() {
        serve()
        val store = MemoryStore(connection("already-new", "r"))
        val net = AbsNet(store)
        val t = runBlocking { net.refreshAfter("old-access") }
        assertEquals("already-new", t.access)
        assertEquals(0, refreshes.get())
        assertEquals(0, store.writes.get())
    }

    @Test
    fun aRefusedRefreshIsUnauthorised() {
        serve(refreshStatus = 401, refreshDelayMs = 0)
        val net = AbsNet(MemoryStore(connection("old-access", "old-refresh")))
        try {
            runBlocking { net.sync("s1", 1.0, 1.0, 10.0) }
            fail("expected a failure")
        } catch (e: AbsError) {
            assertEquals(AbsFailure.UNAUTHORISED, e.failure)
        }
        assertEquals(1, refreshes.get())
    }

    @Test
    fun aNetworkFailureIsNotASignOut() {
        val store = MemoryStore(connection("old-access", "old-refresh"))
        server.shutdown()
        val net = AbsNet(store)
        try {
            runBlocking { net.sync("s1", 1.0, 1.0, 10.0) }
            fail("expected a failure")
        } catch (e: AbsError) {
            assertEquals(AbsFailure.NETWORK, e.failure)
        }
        try {
            runBlocking { net.refreshAfter("old-access") }
            fail("expected a failure")
        } catch (e: AbsError) {
            assertEquals(AbsFailure.NETWORK, e.failure)
        }
        // The tokens are untouched.
        assertTrue(store.json!!.contains("old-refresh"))
    }

    @Test
    fun aBareOkAnswerIsFine() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = MockResponse().setBody("OK")
        }
        val net = AbsNet(MemoryStore(connection("a", "r")))
        runBlocking { net.close("s1", 5.0, 2.0) }
        val req = server.takeRequest()
        assertEquals("/api/session/s1/close", req.path)
        assertEquals("Bearer a", req.getHeader("Authorization"))
    }

    @Test
    fun playSessionRequestAndParse() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = MockResponse().setBody(
                """{"id":"sess","libraryItemId":"it","startTime":12.5,"duration":300,"playMethod":0,
                   "chapters":[{"id":0,"title":"A","start":0,"end":100},{"id":1,"title":"B","start":100,"end":300}],
                   "audioTracks":[{"index":2,"contentUrl":"/api/items/it/file/2","mimeType":"audio/mpeg","startOffset":150,"duration":150},
                                  {"index":1,"contentUrl":"/api/items/it/file/1","mimeType":"audio/mpeg","startOffset":0,"duration":150}]}""",
            )
        }
        val net = AbsNet(MemoryStore(connection("a", "r")))
        val p = runBlocking { net.openPlaySession("it", "device") }
        assertEquals("sess", p.sessionId)
        assertEquals(12.5, p.startTime, 0.0)
        assertEquals(2, p.chapters.size)
        assertEquals(listOf(0.0, 150.0), p.tracks.map { it.offset })
        assertEquals("direct", p.playMethod)
        val body = JSONObject(server.takeRequest().body.readUtf8())
        assertTrue(body.getBoolean("forceDirectPlay"))
        assertEquals("Tippani", body.getJSONObject("deviceInfo").getString("clientName"))
        assertTrue(body.getJSONArray("supportedMimeTypes").length() > 0)
    }

    @Test
    fun bookmarkBodyUsesWholeSecondsAndTitle() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = MockResponse().setBody("OK")
        }
        val net = AbsNet(MemoryStore(connection("a", "r")))
        runBlocking { net.createBookmark("it", 42, "My title") }
        val req = server.takeRequest()
        assertEquals("/api/me/item/it/bookmark", req.path)
        val body = JSONObject(req.body.readUtf8())
        assertEquals(42, body.getInt("time"))
        assertEquals("My title", body.getString("title"))
    }
}
