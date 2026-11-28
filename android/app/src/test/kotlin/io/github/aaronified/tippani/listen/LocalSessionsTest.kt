package io.github.aaronified.tippani.listen

import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.util.Collections

private class VaultStub(var json: String?) : ConnectionStore {
    override fun read(): String? = json
    override fun write(json: String) {
        this.json = json
    }
}

class LocalSessionsTest {
    private lateinit var server: MockWebServer
    private val seen = Collections.synchronizedList(ArrayList<RecordedRequest>())
    private var status = 200
    private var clock = 1_000L

    @Before
    fun start() {
        server = MockWebServer()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                seen.add(request)
                return MockResponse().setResponseCode(status).setBody("OK")
            }
        }
        server.start()
    }

    @After
    fun stop() {
        server.shutdown()
    }

    private fun net(): AbsNet {
        val c = JSONObject().put("serverUrl", server.url("/").toString().trimEnd('/'))
            .put("tokens", JSONObject().put("access", "a").put("refresh", "r"))
        return AbsNet(VaultStub(c.toString()))
    }

    private fun sessions() = LocalSessions(MapKeyValue()) { clock }

    /// A finished session with 120 s listened.
    private fun finished(s: LocalSessions): String {
        val id = s.begin("li-1", "Sapiens", "Yuval", 10.0, 1147.6)
        clock += 120_000
        s.update(id, 130.0, 120.0)
        s.end(id)
        return id
    }

    @Test
    fun oneSessionIsSentOnceAndRemovedAfterA200() = runBlocking {
        val s = sessions()
        val id = finished(s)
        val n = net()
        val device = "dev-1"
        assertEquals(1, s.uploadAll { n.uploadLocalSession(it.toAbsJson(device)) })
        assertEquals(1, seen.size)
        assertEquals("/api/session/local", seen[0].path)
        assertEquals("Bearer a", seen[0].getHeader("Authorization"))
        val body = JSONObject(seen[0].body.readUtf8())
        assertEquals(id, body.getString("id"))
        assertEquals("li-1", body.getString("libraryItemId"))
        assertEquals(3, body.getInt("playMethod"))
        assertEquals(120.0, body.getDouble("timeListening"), 0.001)
        assertEquals(10.0, body.getDouble("startTime"), 0.001)
        assertEquals(130.0, body.getDouble("currentTime"), 0.001)
        assertEquals(1_000L, body.getLong("startedAt"))
        // updatedAt is the last time it was listened to.
        assertEquals(121_000L, body.getLong("updatedAt"))
        assertEquals("dev-1", body.getJSONObject("deviceInfo").getString("deviceId"))
        assertTrue(s.all().isEmpty())
        // Nothing left to send on the next event.
        assertEquals(0, s.uploadAll { n.uploadLocalSession(it.toAbsJson(device)) })
        assertEquals(1, seen.size)
    }

    @Test
    fun aFailureKeepsTheSessionAndTheNextEventSendsIt() = runBlocking {
        val s = sessions()
        val id = finished(s)
        val n = net()
        status = 500
        assertEquals(0, s.uploadAll { n.uploadLocalSession(it.toAbsJson("d")) })
        assertEquals(listOf(id), s.all().map { it.id })
        status = 200
        assertEquals(1, s.uploadAll { n.uploadLocalSession(it.toAbsJson("d")) })
        assertTrue(s.all().isEmpty())
        // Same id both times, so the server can treat the second as the first.
        assertEquals(setOf(id), seen.map { JSONObject(it.body.readUtf8()).getString("id") }.toSet())
    }

    @Test
    fun theSessionBeingListenedToIsNotSentUntilItEnds() = runBlocking {
        val s = sessions()
        val id = s.begin("li-1", "T", "A", 0.0, 100.0)
        clock += 5_000
        s.update(id, 5.0, 5.0)
        val n = net()
        assertEquals(0, s.uploadAll { n.uploadLocalSession(it.toAbsJson("d")) })
        assertEquals(0, seen.size)
        s.end(id)
        assertEquals(1, s.uploadAll { n.uploadLocalSession(it.toAbsJson("d")) })
    }

    @Test
    fun aSessionThatNeverPlayedIsDroppedNotSent() = runBlocking {
        val s = sessions()
        val id = s.begin("li-1", "T", "A", 0.0, 100.0)
        s.end(id)
        assertTrue(s.all().isEmpty())
        assertEquals(0, seen.size)
    }
}
