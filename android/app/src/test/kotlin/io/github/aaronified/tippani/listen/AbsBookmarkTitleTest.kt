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
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

/// `updateBookmarkTitle`: PATCH where the server has it, delete and create where it does not. Either way one
/// bookmark with the new title.
class AbsBookmarkTitleTest {
    private lateinit var server: MockWebServer
    private val seen = java.util.Collections.synchronizedList(ArrayList<String>())
    private val bodies = java.util.Collections.synchronizedList(ArrayList<String>())

    private class Mem(var json: String?) : ConnectionStore {
        override fun read() = json
        override fun write(json: String) {
            this.json = json
        }
    }

    private fun net(): AbsNet {
        val conn = JSONObject().put("serverUrl", server.url("/").toString().trimEnd('/'))
            .put("tokens", JSONObject().put("access", "a").put("refresh", "r")).toString()
        return AbsNet(Mem(conn))
    }

    @Before
    fun start() {
        server = MockWebServer()
        server.start()
    }

    @After
    fun stop() {
        server.shutdown()
    }

    private fun serve(patch: Int, delete: Int = 200) {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                seen.add(request.method + " " + request.path)
                bodies.add(request.body.readUtf8())
                return when (request.method) {
                    "PATCH" -> MockResponse().setResponseCode(patch).setBody("{}")
                    "DELETE" -> MockResponse().setResponseCode(delete).setBody("OK")
                    else -> MockResponse().setBody("""{"time":10}""")
                }
            }
        }
    }

    @Test
    fun aServerWithPatchGetsOneRequest() = runBlocking {
        serve(patch = 200)
        net().updateBookmarkTitle("li-1", 10, "Call me Ishmael")
        assertEquals(listOf("PATCH /api/me/item/li-1/bookmark"), seen)
        val j = JSONObject(bodies[0])
        assertEquals(10, j.getInt("time"))
        assertEquals("Call me Ishmael", j.getString("title"))
    }

    @Test
    fun aServerWithoutPatchGetsDeleteThenCreateAtTheSameTime() = runBlocking {
        serve(patch = 404)
        net().updateBookmarkTitle("li-1", 10, "Call me Ishmael")
        assertEquals(
            listOf("PATCH /api/me/item/li-1/bookmark", "DELETE /api/me/item/li-1/bookmark/10", "POST /api/me/item/li-1/bookmark"),
            seen,
        )
        assertEquals("Call me Ishmael", JSONObject(bodies[2]).getString("title"))
        assertEquals(10, JSONObject(bodies[2]).getInt("time"))
    }

    @Test
    fun aDeleteThatFindsNothingStillCreates() = runBlocking {
        serve(patch = 405, delete = 404)
        net().updateBookmarkTitle("li-1", 10, "t")
        assertTrue(seen.last().startsWith("POST"))
    }

    @Test
    fun aServerErrorIsNotRetriedAsDeleteAndCreate() = runBlocking {
        serve(patch = 500)
        try {
            net().updateBookmarkTitle("li-1", 10, "t")
            fail("expected an error")
        } catch (e: AbsError) {
            assertEquals(AbsFailure.SERVER, e.failure)
        }
        assertEquals(1, seen.size)
    }

    @Test
    fun theSessionMetadataIsParsed() {
        val p = AbsNet.parsePlay(
            JSONObject("""{"id":"s","libraryItemId":"li","mediaMetadata":{"isbn":"978","asin":null,"language":"English"}}"""),
        )
        assertEquals("978", p.isbn)
        assertEquals("", p.asin)
        assertEquals("English", p.language)
        assertEquals("", AbsNet.parsePlay(JSONObject("""{"id":"s"}""")).isbn)
    }
}
